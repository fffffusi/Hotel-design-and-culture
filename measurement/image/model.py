from pathlib import Path
import torch
from torch import nn
from transformers import CLIPVisionModelWithProjection
from .config import (
    DIMENSIONS,
    SCENE_CLASSES,
    HEAD_HIDDEN_DIM,
    HEAD_DROPOUT,
    UNFREEZE_LAST_BLOCKS,
)


class SixDimensionCLIP(nn.Module):
    def __init__(self, base_model_path: str | Path, local_files_only: bool = True):
        super().__init__()
        self.vision = CLIPVisionModelWithProjection.from_pretrained(
            str(base_model_path), local_files_only=local_files_only
        )
        n = int(self.vision.config.projection_dim)
        if n != 768:
            raise ValueError("Visual backbone projection dimension must be 768.")
        self.trunk = nn.Sequential(
            nn.LayerNorm(n),
            nn.Linear(n, HEAD_HIDDEN_DIM),
            nn.GELU(),
            nn.Dropout(HEAD_DROPOUT),
        )
        self.heads = nn.ModuleDict(
            {
                dimension: nn.Linear(HEAD_HIDDEN_DIM, limits["max"] - limits["min"] + 1)
                for dimension, limits in DIMENSIONS.items()
            }
        )
        self.scene_head = nn.Linear(HEAD_HIDDEN_DIM, len(SCENE_CLASSES))

    def set_vision_trainable(
        self, enabled: bool, last_n_blocks: int = UNFREEZE_LAST_BLOCKS
    ):
        for parameter in self.vision.parameters():
            parameter.requires_grad = False
        if enabled:
            for block in self.vision.vision_model.encoder.layers[-last_n_blocks:]:
                for parameter in block.parameters():
                    parameter.requires_grad = True
            for parameter in self.vision.vision_model.post_layernorm.parameters():
                parameter.requires_grad = True
            for parameter in self.vision.visual_projection.parameters():
                parameter.requires_grad = True

    def forward(self, pixel_values):
        if any(parameter.requires_grad for parameter in self.vision.parameters()):
            embeddings = self.vision(pixel_values=pixel_values).image_embeds
        else:
            with torch.no_grad():
                embeddings = self.vision(pixel_values=pixel_values).image_embeds
        shared = self.trunk(embeddings)
        outputs = {dimension: head(shared) for dimension, head in self.heads.items()}
        outputs["scene"] = self.scene_head(shared)
        return outputs
