DIMENSION_KEYS = (
    "space_openness",
    "spatial_warmth",
    "modern_traditional",
    "luxury_refinement",
    "visual_complexity",
    "local_cultural_identity",
)
DIMENSION_LABELS = (
    "Spatial openness",
    "Overall spatial warmth",
    "Modern-traditional style",
    "Luxury and refinement",
    "Visual complexity",
    "Local cultural identity",
)
DIMENSION_LABELS_ZH = (
    "空间开放性",
    "整体空间温暖氛围",
    "现代-传统风格",
    "豪华精致感",
    "视觉复杂度",
    "地方文化特色",
)
DIMENSION_DEFINITIONS = {
    "space_openness": "Spatial scale, openness, and enclosure.",
    "spatial_warmth": "Warm, cozy, welcoming, or homelike spatial atmosphere created by design and furnishings.",
    "modern_traditional": "Modern or traditional interior and architectural style orientation.",
    "luxury_refinement": "Upscale quality and refinement of materials, furnishings, and craftsmanship.",
    "visual_complexity": "Density and complexity of furnishings, decoration, and visual organization.",
    "local_cultural_identity": "Local cultural elements in architecture, furnishings, decoration, and spatial atmosphere (excluding food).",
}
IMAGE_DIMENSIONS = {
    key: {"min": lower, "max": 2}
    for key, lower in zip(DIMENSION_KEYS, (0, -2, -2, 0, 0, 0))
}
SCENE_CLASSES = (
    "Lobby",
    "Building exterior",
    "Guest room",
    "Indoor public space",
    "Courtyard or pool area",
    "Bathroom",
    "Decorative details",
    "Corridor",
)
