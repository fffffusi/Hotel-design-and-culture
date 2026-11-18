DIMENSION_KEYS = (
    "space_openness",
    "spatial_warmth",
    "modern_traditional",
    "luxury_refinement",
    "visual_complexity",
    "local_cultural_identity",
)
DIMENSION_LABELS = ("空间开放性", "整体空间温暖氛围", "现代与传统风格观感", "豪华精致感", "视觉复杂度", "地方文化特色")
DIMENSION_DEFINITIONS = {
    "space_openness": "空间尺度、开敞与围合、宽敞与拥挤。",
    "spatial_warmth": "整体空间通过设计和布置呈现的温暖、温馨、亲切或居家氛围。",
    "modern_traditional": "空间的现代与传统风格观感。",
    "luxury_refinement": "空间设计呈现的高档、精致与豪华感。",
    "visual_complexity": "陈设、装饰和视觉组织的简约或繁复程度。",
    "local_cultural_identity": "建筑、陈设、装饰或空间氛围中的地方文化表达；不包含餐饮内容。",
}
IMAGE_DIMENSIONS = {
    key: {"min": lower, "max": 2}
    for key, lower in zip(DIMENSION_KEYS, (0, -2, -2, 0, 0, 0))
}
SCENE_CLASSES = ("大堂", "建筑外观", "客房", "室内公共空间", "庭院或泳池空间", "浴室", "装饰细节", "走廊")
