"""Fine-tune Laya (multilingual) as the routing gate in front of the order parser.

Needs the separate Laya environment, not the backend venv:
    uv venv laya-venv --python 3.12
    uv pip install --python laya-venv/bin/python torch --index-url https://download.pytorch.org/whl/cu128
    uv pip install --python laya-venv/bin/python laya
Then, from backend/:
    laya-venv/bin/python scripts/agent_datagen/train_router.py prepare
    laya-venv/bin/python scripts/agent_datagen/train_router.py train
    laya-venv/bin/python scripts/agent_datagen/train_router.py evaluate

The model (over 1 GB) is written to ~/.cache/maneeo/laya-router, outside the repo.
"""

import json
import os
import random
import sys
import time
from pathlib import Path

BACKEND = Path(__file__).resolve().parents[3]
DATA = BACKEND / "tests" / "bot" / "agent_eval" / "generated"
WORK = Path.home() / ".cache" / "maneeo" / "laya-router"
TRAIN, VALID, MODEL = WORK / "train.jsonl", WORK / "valid.jsonl", WORK / "model"
BASE = "convaiinnovations/laya"  # subfolder "multilingual"


def base_dir() -> Path:
    """The multilingual checkpoint only: the repo also holds two other checkpoints we do not need."""
    from huggingface_hub import snapshot_download

    return Path(snapshot_download(BASE, allow_patterns=["multilingual/*"])) / "multilingual"


sys.path.insert(0, str(BACKEND))
from scripts.bot.agent_datagen.intents import INTENTS  # noqa: E402

QUESTION = {
    "type": "choice",
    "instructions": "What is the customer doing in this WhatsApp message to a grocery shop?",
    "criteria": INTENTS,
}
ORDERS_FROM_PARSER_DATA = 800


def prepare() -> None:
    rng = random.Random(11)
    rows = [json.loads(line) for line in (DATA / "routing.jsonl").open(encoding="utf-8")]
    examples = [(r["message"], r["target"]) for r in rows if r["agree"]]
    orders = [json.loads(line)["message"] for line in (DATA / "accepted.jsonl").open(encoding="utf-8")
              if json.loads(line)["items"]]  # fmt: skip
    rng.shuffle(orders)
    examples += [(m, "order") for m in orders[:ORDERS_FROM_PARSER_DATA]]
    rng.shuffle(examples)

    by_intent: dict[str, list[str]] = {}
    for message, intent in examples:
        by_intent.setdefault(intent, []).append(message)
    train, valid = [], []
    for intent, messages in by_intent.items():  # stratified 90 / 10 split
        cut = max(1, len(messages) // 10)
        valid += [(m, intent) for m in messages[:cut]]
        train += [(m, intent) for m in messages[cut:]]

    WORK.mkdir(parents=True, exist_ok=True)
    for path, data in ((TRAIN, train), (VALID, valid)):
        with path.open("w", encoding="utf-8") as f:
            for message, intent in data:
                f.write(json.dumps({"state": message, "questions": {"route": QUESTION},
                                    "expected": {"route": intent}}, ensure_ascii=False) + "\n")  # fmt: skip
    counts = {k: len(v) for k, v in sorted(by_intent.items())}
    print(f"train {len(train)}, valid {len(valid)}; per intent: {counts}")


def train() -> None:
    os.environ.setdefault("PYTORCH_CUDA_ALLOC_CONF", "expandable_segments:True")
    import laya.train as T

    base = base_dir()
    load = T.load_checkpoint

    def load_with_frozen_embeddings(model_dir: str):  # type: ignore[no-untyped-def]
        """The 256k-word embedding table (~200M of 322M params) does not fit a 4 GB GPU's
        optimiser state; freeze it and train the rest."""
        model, tok, cfg = load(model_dir)
        for name, p in model.named_parameters():
            if "embed" in name.lower():
                p.requires_grad_(False)
        return model, tok, cfg

    T.load_checkpoint = load_with_frozen_embeddings
    start = time.time()
    summary = T.finetune(str(TRAIN), str(base), str(MODEL),
                         T.TrainConfig(epochs=4, micro_batch=4, grad_accum=16, log_every=25), device="cuda")  # fmt: skip
    print(f"trained in {(time.time() - start) / 60:.1f} min")
    print(json.dumps(summary, default=str)[:800])


def evaluate() -> None:
    import laya

    from tests.bot.agent_eval.cases import CASES
    from tests.bot.agent_eval.gold_cases import GOLD

    def scores(agent, messages: list[str]) -> list[dict[str, float]]:  # type: ignore[no-untyped-def]
        out = agent.predict_batch(messages, {"route": QUESTION}, batch_size=16)
        return [dict(zip(INTENTS, r["answers"]["route"]["probabilities"], strict=True))
                if isinstance(r["answers"]["route"]["probabilities"], list)
                else r["answers"]["route"]["probabilities"] for r in out]  # fmt: skip

    valid = [json.loads(line) for line in VALID.open(encoding="utf-8")]
    test = [(m, bool(items)) for _, m, items in GOLD + CASES]
    models = {"base (untrained)": laya.load(str(base_dir()), device="cuda")}
    if MODEL.exists():
        models["fine-tuned"] = laya.load(str(MODEL), device="cuda")

    for label, agent in models.items():
        vp = scores(agent, [r["state"] for r in valid])
        v_acc = sum(
            max(p, key=p.get) == r["expected"]["route"] for p, r in zip(vp, valid, strict=True)
        )
        tp = scores(agent, [m for m, _ in test])
        print(f"\n=== {label} ===")
        print(f"held-out generated messages: intent accuracy {v_acc}/{len(valid)}")
        print("gate = skip the parser when the top intent is not 'order' and its probability >= T")
        print(
            f"   T    orders wrongly skipped (of {sum(o for _, o in test)})   non-orders skipped (of {sum(not o for _, o in test)})"
        )
        for t in (0.5, 0.7, 0.8, 0.9, 0.95, 0.98):
            skip = [max(p, key=p.get) != "order" and max(p.values()) >= t for p in tp]
            bad = [
                (m, p) for (m, is_order), s, p in zip(test, skip, tp, strict=True) if s and is_order
            ]
            good = sum(s and not is_order for (_, is_order), s in zip(test, skip, strict=True))
            print(f"  {t:.2f}   {len(bad):3}                               {good:3}")
        t = 0.9
        print(f"orders wrongly skipped at T={t}:")
        for (m, is_order), p in zip(test, tp, strict=True):
            top = max(p, key=p.get)
            if is_order and top != "order" and p[top] >= t:
                print(f"     {m[:70]!r} -> {top} {p[top]:.2f}")
        print(f"non-orders still sent to the parser at T={t} (sample):")
        shown = 0
        for (m, is_order), p in zip(test, tp, strict=True):
            top = max(p, key=p.get)
            if not is_order and not (top != "order" and p[top] >= t) and shown < 12:
                print(f"     {m[:70]!r} -> {top} {p[top]:.2f}")
                shown += 1


if __name__ == "__main__":
    {"prepare": prepare, "train": train, "evaluate": evaluate}[sys.argv[1]]()
