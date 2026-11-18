from __future__ import annotations
from typing import Dict
import torch
from torch import Tensor, nn
from .schema import DIMENSIONS, DIRECTION_WIDTH, DOMAIN_NAMES, VALENCE_CLASSES


class DomainHeads(nn.Module):
    def __init__(
        self,
        input_dim: int = 1536,
        hidden_dim: int = 64,
        dropout: float = 0.3,
        domain: str = "review",
    ) -> None:
        super().__init__()
        if domain not in DOMAIN_NAMES:
            raise ValueError(f"未知任务域: {domain}")
        if input_dim <= 0 or hidden_dim <= 0 or (not 0 <= dropout < 1):
            raise ValueError("input_dim/hidden_dim 必须为正，dropout 必须在 [0,1)。")
        self.domain = domain
        self.input_dim = input_dim
        self.num_dimensions = len(DIMENSIONS)
        self.hidden = nn.Sequential(
            nn.LayerNorm(input_dim),
            nn.Linear(input_dim, hidden_dim),
            nn.GELU(),
            nn.Dropout(dropout),
        )
        self.mention_head = nn.Linear(hidden_dim, self.num_dimensions)
        self.direction_head = nn.Linear(
            hidden_dim, self.num_dimensions * DIRECTION_WIDTH
        )
        self.valence_head = (
            nn.Linear(hidden_dim, self.num_dimensions * len(VALENCE_CLASSES))
            if domain == "review"
            else None
        )

    def forward(
        self, features: Tensor, *, mention_only: bool = False
    ) -> Dict[str, Tensor | None]:
        if features.ndim != 2 or features.shape[-1] != self.input_dim:
            raise ValueError(f"特征应为 [N,{self.input_dim}]，实际为 {tuple(features.shape)}")
        hidden = self.hidden(features)
        count = features.shape[0]
        return {
            "mention": self.mention_head(hidden),
            "direction": self.direction_head(hidden).reshape(
                count, self.num_dimensions, DIRECTION_WIDTH
            )
            if not mention_only
            else None,
            "valence": self.valence_head(hidden).reshape(
                count, self.num_dimensions, len(VALENCE_CLASSES)
            )
            if self.valence_head is not None and (not mention_only)
            else None,
        }

    def forward_label_features(
        self, features: Tensor, *, mention_only: bool = False
    ) -> Dict[str, Tensor | None]:
        if (
            features.ndim != 3
            or features.shape[1] != self.num_dimensions
            or features.shape[2] != self.input_dim
        ):
            raise ValueError(
                f"标签特征应为 [N,{self.num_dimensions},{self.input_dim}]，实际为 {tuple(features.shape)}"
            )
        if isinstance(self.hidden, nn.Sequential):
            hidden = features
            for layer in self.hidden:
                if isinstance(layer, nn.Dropout):
                    mask = layer(
                        hidden.new_ones((hidden.shape[0], 1, hidden.shape[-1]))
                    )
                    hidden = hidden * mask
                else:
                    hidden = layer(hidden)
        else:
            hidden = self.hidden(features)

        def dimension_logits(layer: nn.Linear, width: int) -> Tensor:
            weight = layer.weight.reshape(self.num_dimensions, width, -1)
            bias = layer.bias.reshape(self.num_dimensions, width)
            return torch.einsum("ndh,dwh->ndw", hidden, weight) + bias

        return {
            "mention": dimension_logits(self.mention_head, 1).squeeze(-1),
            "direction": dimension_logits(self.direction_head, DIRECTION_WIDTH)
            if not mention_only
            else None,
            "valence": dimension_logits(self.valence_head, len(VALENCE_CLASSES))
            if self.valence_head is not None and (not mention_only)
            else None,
        }
