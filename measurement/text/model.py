from __future__ import annotations
from pathlib import Path
import torch
from torch import nn
from .heads import DomainHeads
from .schema import DIMENSIONS, DOMAIN_NAMES

ARCHITECTURE = "xlmr_partial_finetune"
TOKENIZER_PROTOCOL = "xlmr_bos_content_eos_full_coverage"


# 正文token按六个标签query读取；窗口先验保留新增token数/正文token数。
class LabelWiseTokenAttention(nn.Module):
    def __init__(self, hidden_size: int, num_labels: int = len(DIMENSIONS)):
        super().__init__()
        if hidden_size < 1 or num_labels < 1:
            raise ValueError("attention hidden_size/num_labels必须为正")
        self.queries = nn.Parameter(torch.zeros(num_labels, hidden_size))

    def forward(
        self,
        tokens: torch.Tensor,
        content_mask: torch.Tensor,
        token_prior: torch.Tensor | None = None,
    ) -> torch.Tensor:
        if tokens.ndim != 2 or content_mask.shape != tokens.shape[:1]:
            raise ValueError("attention输入应为[token,hidden]和[token]mask")
        if tokens.shape[-1] != self.queries.shape[-1]:
            raise ValueError("attention hidden宽度不匹配")
        valid = content_mask.bool()
        if token_prior is not None:
            if token_prior.shape != content_mask.shape:
                raise ValueError("token_prior应与正文mask形状一致")
            if (
                not torch.isfinite(token_prior[valid]).all()
                or (token_prior[valid] < 0).any()
            ):
                raise ValueError("token_prior有效位置必须为有限非负值")
            valid = valid & (token_prior > 0)
        selected = tokens[valid].float()
        if not torch.isfinite(selected).all():
            raise FloatingPointError("编码器有效正文token出现非有限值")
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
        raise ValueError("token向量应为[窗,token,hidden]，正文mask应为[窗,token]")
    content = content_mask.bool()
    if not torch.isfinite(tokens[content]).all():
        raise FloatingPointError("编码器有效正文token出现非有限值")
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
            raise ValueError("task_mode只支持multitask或mention_only")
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
            raise ValueError("编码器必须为xlm-roberta模型")
        layers = self.encoder.encoder.layer
        if not 1 <= int(trainable_last_n) <= len(layers):
            raise ValueError("trainable_last_n必须在1到编码器层数之间")
        if pooling not in ("mean", "mean_max", "label_attention"):
            raise ValueError("pooling只支持mean、mean_max或label_attention")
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
        self.heads = nn.ModuleDict(
            {
                domain: DomainHeads(width, hidden_dim, dropout, domain)
                for domain in DOMAIN_NAMES
            }
        )
        self.evidence_heads = None
        if evidence_aux:
            with torch.random.fork_rng(devices=[]):
                self.evidence_heads = nn.ModuleDict(
                    {
                        domain: nn.Linear(int(self.encoder.config.hidden_size), 2)
                        for domain in DOMAIN_NAMES
                    }
                )
        if self.task_mode == "mention_only":
            for head in self.heads.values():
                head.direction_head.requires_grad_(False)
                if head.valence_head is not None:
                    head.valence_head.requires_grad_(False)
        self.train(True)

    def train(self, mode: bool = True):
        super().train(mode)
        self.encoder.eval()
        if mode:
            self.encoder.encoder.training = True
            for layer in self.encoder.encoder.layer[-self.trainable_last_n :]:
                layer.train(True)
        return self

    # 前三个输入为[W,L]；窗口映射/权重为[W]；领域编码为[N]（0评论、1营销）。
    def forward(
        self,
        input_ids,
        attention_mask,
        content_mask,
        window_document,
        window_weight,
        document_domains,
    ):
        if (
            input_ids.ndim != 2
            or attention_mask.shape != input_ids.shape
            or content_mask.shape != input_ids.shape
        ):
            raise ValueError("token ID与两个mask必须为相同的[窗口,token]形状")
        if (
            window_document.shape != (input_ids.shape[0],)
            or window_weight.shape != window_document.shape
        ):
            raise ValueError("窗口到文档的映射与窗口权重必须为[窗口]形状")
        if document_domains.ndim != 1 or not document_domains.numel():
            raise ValueError("document_domains必须为非空[文档]张量")
        if window_document.dtype != torch.long or document_domains.dtype != torch.long:
            raise ValueError("文档映射和领域编码必须为torch.long")
        count = document_domains.numel()
        if (document_domains < 0).any() or (
            document_domains >= len(DOMAIN_NAMES)
        ).any():
            raise ValueError("领域编码必须为0(review)或1(marketing)")
        if (
            (window_document < 0).any()
            or (window_document >= count).any()
            or torch.unique(window_document).numel() != count
        ):
            raise ValueError("每个文档必须对应至少一个窗口")
        if not torch.isfinite(window_weight).all() or (window_weight < 0).any():
            raise ValueError("窗口权重必须有限且非负")
        tokens = self.encoder(
            input_ids=input_ids, attention_mask=attention_mask, use_cache=False
        ).last_hidden_state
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
            result = self._domain_outputs(features, document_domains, label_wise=True)
            return self._attach_evidence(result, tokens, window_document)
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
        result = self._domain_outputs(features, document_domains, label_wise=False)
        return self._attach_evidence(result, tokens, window_document)

    def _attach_evidence(self, result, tokens, window_document):
        if self.evidence_heads is not None and self.training:
            for domain, output in result.items():
                selected = (window_document[:, None] == output["indices"][None, :]).any(
                    1
                )
                output["evidence_windows"] = selected
                output["evidence_logits"] = self.evidence_heads[domain](
                    tokens[selected]
                )
        return result

    def _domain_outputs(self, features, document_domains, *, label_wise):
        result = {}
        for code, domain in enumerate(DOMAIN_NAMES):
            indices = (
                (document_domains == code).nonzero(as_tuple=True)[0].to(features.device)
            )
            if indices.numel():
                selected = features.index_select(0, indices)
                mention_only = self.task_mode == "mention_only"
                outputs = (
                    self.heads[domain].forward_label_features(
                        selected, mention_only=mention_only
                    )
                    if label_wise
                    else self.heads[domain](selected, mention_only=mention_only)
                )
                result[domain] = {"indices": indices, **outputs}
        return result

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
