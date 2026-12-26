import io
from collections.abc import Sequence
from typing import Protocol

import numpy as np
from PIL import Image

MODEL_ID = "dinov2-small-onnx-v1"
EMBEDDING_DIM = 384

_RESIZE_EDGE = 256
_CROP = 224
_MEAN = np.array([0.485, 0.456, 0.406], dtype=np.float32)
_STD = np.array([0.229, 0.224, 0.225], dtype=np.float32)


class ImageEmbedder(Protocol):
    model_id: str
    dim: int

    def embed(self, data: bytes) -> list[float]: ...


def pack_vector(vector: Sequence[float]) -> bytes:
    return np.asarray(vector, dtype="<f4").tobytes()


def unpack_vector(raw: bytes) -> np.ndarray:
    return np.frombuffer(raw, dtype="<f4")


def _preprocess(data: bytes) -> np.ndarray:
    with Image.open(io.BytesIO(data)) as source:
        image = source.convert("RGB")
    width, height = image.size
    scale = _RESIZE_EDGE / min(width, height)
    new_size = (max(_CROP, round(width * scale)), max(_CROP, round(height * scale)))
    image = image.resize(new_size, Image.Resampling.BICUBIC)
    left = (image.width - _CROP) // 2
    top = (image.height - _CROP) // 2
    image = image.crop((left, top, left + _CROP, top + _CROP))
    array = (np.asarray(image, dtype=np.float32) / 255.0 - _MEAN) / _STD
    return np.ascontiguousarray(array.transpose(2, 0, 1)[None, ...], dtype=np.float32)


class OnnxEmbedder:
    """DINOv2-small through ONNX Runtime on CPU. Output is L2-normalised."""

    model_id = MODEL_ID
    dim = EMBEDDING_DIM

    def __init__(self, model_path: str) -> None:
        import onnxruntime as ort

        self._session = ort.InferenceSession(model_path, providers=["CPUExecutionProvider"])
        self._input = self._session.get_inputs()[0].name
        names = [o.name for o in self._session.get_outputs()]
        self._output = "pooler_output" if "pooler_output" in names else names[0]
        self._is_token_sequence = self._output != "pooler_output"

    def embed(self, data: bytes) -> list[float]:
        pixels = _preprocess(data)
        result = self._session.run([self._output], {self._input: pixels})[0]
        vector = result[0, 0] if self._is_token_sequence else result[0]
        vector = np.asarray(vector, dtype=np.float32)
        norm = float(np.linalg.norm(vector))
        if norm == 0.0 or vector.shape[0] != EMBEDDING_DIM:
            raise ValueError("embedding model returned an unusable vector")
        normalised: list[float] = (vector / norm).tolist()
        return normalised
