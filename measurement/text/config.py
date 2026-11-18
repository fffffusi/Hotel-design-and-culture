MODEL_KWARGS = {
    "trainable_last_n": 2,
    "hidden_dim": 64,
    "dropout": 0.3,
    "pooling": "label_attention",
    "gradient_checkpointing": False,
    "task_mode": "multitask",
    "evidence_aux": True,
}
TOKENIZATION = {"max_length": 384, "stride": 64, "evidence_aux": True}
