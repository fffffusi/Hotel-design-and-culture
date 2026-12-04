from __future__ import annotations
from ..dimensions import DIMENSION_LABELS, DIMENSION_LABELS_ZH

DIMENSIONS = (
    "space_openness",
    "spatial_warmth",
    "modern_traditional",
    "luxury_refinement",
    "visual_complexity",
    "local_cultural_identity",
)
DIMENSION_EN = DIMENSION_LABELS
DIMENSION_ZH = DIMENSION_LABELS_ZH
# Direction categories per dimension; slot 4 is unused padding for D5 and D6.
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
