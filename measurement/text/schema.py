from __future__ import annotations
from ..dimensions import DIMENSION_LABELS

DOMAIN_NAMES = ("review", "marketing")
DIMENSIONS = (
    "space_openness",
    "spatial_warmth",
    "modern_traditional",
    "luxury_refinement",
    "visual_complexity",
    "local_cultural_identity",
)
DIMENSION_ZH = DIMENSION_LABELS
# 方向类别按维度固定；D5、D6的第4个输出位置为padding。
DIRECTION_CLASSES = (
    ("open", "closed", "standard", "unclear"),
    ("warm", "cool", "neutral", "unclear"),
    ("modern", "traditional", "mixed", "unclear"),
    ("high", "standard", "low", "unclear"),
    ("complex", "simple", "unclear"),
    ("local", "generic", "unclear"),
)
DIRECTION_WIDTH = 4
VALENCE_CLASSES = ("positive", "negative", "neutral", "unclear")
