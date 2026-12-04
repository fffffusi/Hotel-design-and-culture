from __future__ import annotations
from pathlib import Path
import torch
from torch import nn
from .heads import MultitaskHeads
from .schema import DIMENSIONS

ARCHITECTURE = "xlmr_partial_finetune"
TOKENIZER_PROTOCOL = "xlmr_bos_content_eos_full_coverage"


# Attend over content tokens with six label-specific queries; window priors weight unique tokens per window.
class LabelWiseTokenAttention(nn.Module):
    def __init__(self, hidden_size: int, num_labels: int = len(DIMENSIONS)):
        super().__init__()
        if hidden_size < 1 or num_labels < 1:
            raise ValueError("Attention hidden_size and num_labels must be positive.")
        self.queries = nn.Parameter(torch.zeros(num_labels, hidden_size))

    def forward(
        self,
        tokens: torch.Tensor,
        content_mask: torch.Tensor,
        token_prior: torch.Tensor | None = None,
    ) -> torch.Tensor:
        if tokens.ndim != 2 or content_mask.shape != tokens.shape[:1]:
            raise ValueError("Expected tokens of shape [tokens, hidden] and content_mask of shape [tokens].")
        if tokens.shape[-1] != self.queries.shape[-1]:
            raise ValueError("Token hidden size does not match query hidden size.")
        valid = content_mask.bool()
        if token_prior is not None:
            if token_prior.shape != content_mask.shape:
                raise ValueError("token_prior must match content_mask shape.")
            if (
                not torch.isfinite(token_prior[valid]).all()
                or (token_prior[valid] < 0).any()
            ):
                raise ValueError("Valid token_prior entries must be finite and non-negative.")
            valid = valid & (token_prior > 0)
        selected = tokens[valid].float()
        if not torch.isfinite(selected).all():
            raise FloatingPointError("Non-finite encoder activations detected on valid content tokens.")
        if not len(selected):
            return self.queries.float() * 0.0
        with torch.autocast(device_type=tokens.device.type, enabled=False):
            scores = torch.einsum("th,dh->dt", selected, self.queries.float())
            if token_prior is not None:
                scores = scores + token_prior[valid].float().log().unsqueeze(0)
            weights = torch.softmax(scores, dim=-1)
            return torch.einsum("dt,th->dh", weights, selected)


def masked_content_mean(
    tokens: torch.Tensor, content_mask: torch.Tensor
) -> torch.Tensor:
    if tokens.ndim != 3 or content_mask.shape != tokens.shape[:2]:
        raise ValueError("Expected tokens of shape [windows, tokens, hidden] and content_mask of shape [windows, tokens].")
    content = content_mask.bool()
    if not torch.isfinite(tokens[content]).all():
        raise FloatingPointError("Non-finite encoder activations detected on valid content tokens.")
    valid = content.unsqueeze(-1)
    safe = torch.where(
        valid, tokens.float(), torch.zeros_like(tokens, dtype=torch.float32)
    )
    return safe.sum(1) / valid.sum(1).clamp_min(1)


class PartialFineTuneModel(nn.Module):
    def __init__(
        self,
        model_dir: str | Path,
        trainable_last_n: int = 2,
        hidden_dim: int = 64,
        dropout: float = 0.3,
        pooling: str = "label_attention",
        gradient_checkpointing: bool = False,
        task_mode: str = "multitask",
        evidence_aux: bool = True,
        local_files_only: bool = True,
    ):
        super().__init__()
        if task_mode not in ("multitask", "mention_only"):
            raise ValueError("task_mode must be 'multitask' or 'mention_only'.")
        self.task_mode = task_mode
        from transformers import AutoModel

        model_source = (
            str(Path(model_dir).resolve())
            if Path(model_dir).exists()
            else str(model_dir)
        )
        self.encoder = AutoModel.from_pretrained(
            model_source,
            local_files_only=local_files_only,
            trust_remote_code=False,
            use_safetensors=True,
            attn_implementation="eager",
            add_pooling_layer=False,
        )
        if self.encoder.config.model_type != "xlm-roberta":
            raise ValueError("Encoder model_type must be 'xlm-roberta'.")
        layers = self.encoder.encoder.layer
        if not 1 <= int(trainable_last_n) <= len(layers):
            raise ValueError("trainable_last_n must be between 1 and the number of encoder layers.")
        if pooling not in ("mean", "mean_max", "label_attention"):
            raise ValueError("pooling must be 'mean', 'mean_max', or 'label_attention'.")
        self.trainable_last_n = int(trainable_last_n)
        self.pooling = pooling
        self.encoder.requires_grad_(False)
        for layer in layers[-self.trainable_last_n :]:
            layer.requires_grad_(True)
        self.encoder.config.use_cache = False
        if gradient_checkpointing:
            self.encoder.gradient_checkpointing_enable(
                gradient_checkpointing_kwargs={"use_reentrant": False}
            )
            for layer in layers[: -self.trainable_last_n]:
                if hasattr(layer, "gradient_checkpointing"):
                    layer.gradient_checkpointing = False
        width = int(self.encoder.config.hidden_size) * (
            2 if pooling == "mean_max" else 1
        )
        self.feature_dim = width
        self.label_attention = (
            LabelWiseTokenAttention(int(self.encoder.config.hidden_size))
            if pooling == "label_attention"
            else None
        )
        self.head = MultitaskHeads(width, hidden_dim, dropout)
        self.evidence_head = None
        if evidence_aux:
            with torch.random.fork_rng(devices=[]):
                self.evidence_head = nn.Linear(int(self.encoder.config.hidden_size), 2)
        if self.task_mode == "mention_only":
            self.head.direction_head.requires_grad_(False)
            self.head.valence_head.requires_grad_(False)
        self.train(True)

    def train(self, mode: bool = True):
        super().train(mode)
        self.encoder.eval()
        if mode:
            self.encoder.encoder.training = True
            for layer in self.encoder.encoder.layer[-self.trainable_last_n :]:
                layer.train(True)
        return self

    # input_ids, attention_mask, content_mask: [W, L]; window_document, window_weight: [W].
    def forward(
        self,
        input_ids,
        attention_mask,
        content_mask,
        window_document,
        window_weight,
    ):
        if (
            input_ids.ndim != 2
            or attention_mask.shape != input_ids.shape
            or content_mask.shape != input_ids.shape
        ):
            raise ValueError("input_ids, attention_mask, and content_mask must share shape [windows, tokens].")
        if (
            window_document.shape != (input_ids.shape[0],)
            or window_weight.shape != window_document.shape
        ):
            raise ValueError("window_document and window_weight must have shape [windows].")
        if window_document.dtype != torch.long or not window_document.numel():
            raise ValueError("window_document must be a non-empty torch.long tensor.")
        if (window_document < 0).any():
            raise ValueError("window_document indices must be non-negative.")
        count = int(window_document.max().item()) + 1
        if torch.unique(window_document).numel() != count:
            raise ValueError("Every document index must map to at least one window.")
        if not torch.isfinite(window_weight).all() or (window_weight < 0).any():
            raise ValueError("window_weight values must be finite and non-negative.")
        tokens = self.encoder(
            input_ids=input_ids, attention_mask=attention_mask, use_cache=False
        ).last_hidden_state
        mention_only = self.task_mode == "mention_only"
        if self.pooling == "label_attention":
            content = content_mask.bool()
            token_prior = (
                (window_weight / content.sum(1).clamp_min(1))
                .unsqueeze(1)
                .expand_as(content)
            )
            label_features = []
            for index in range(count):
                chosen = window_document == index
                label_features.append(
                    self.label_attention(
                        tokens[chosen].reshape(-1, tokens.shape[-1]),
                        content[chosen].reshape(-1),
                        token_prior[chosen].reshape(-1),
                    )
                )
            features = torch.stack(label_features)
            outputs = self.head.forward_label_features(
                features, mention_only=mention_only
            )
        else:
            window_mean = masked_content_mean(tokens, content_mask)
            documents = []
            for index in range(count):
                chosen = window_document == index
                weights = window_weight[chosen]
                value = (window_mean[chosen] * weights[:, None]).sum(
                    0
                ) / weights.sum().clamp_min(1)
                if self.pooling == "mean_max":
                    value = torch.cat((value, window_mean[chosen].max(0).values))
                documents.append(value)
            features = torch.stack(documents)
            outputs = self.head(features, mention_only=mention_only)
        if self.evidence_head is not None and self.training:
            outputs["evidence_windows"] = torch.ones_like(window_document, dtype=torch.bool)
            outputs["evidence_logits"] = self.evidence_head(tokens)
        return outputs

    def parameter_counts(self):
        return {
            "encoder_total": sum((p.numel() for p in self.encoder.parameters())),
            "encoder_trainable": sum(
                (p.numel() for p in self.encoder.parameters() if p.requires_grad)
            ),
            "heads_trainable": sum(
                (p.numel() for p in self.parameters() if p.requires_grad)
            )
            - sum((p.numel() for p in self.encoder.parameters() if p.requires_grad)),
            "attention_trainable": sum(
                (
                    p.numel()
                    for p in self.label_attention.parameters()
                    if p.requires_grad
                )
            )
            if self.label_attention is not None
            else 0,
            "total": sum((p.numel() for p in self.parameters())),
            "trainable": sum((p.numel() for p in self.parameters() if p.requires_grad)),
        }
