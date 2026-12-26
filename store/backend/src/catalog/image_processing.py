import hashlib
import io
from dataclasses import dataclass

from PIL import Image, ImageOps

from src.catalog.image_models import MAX_STORED_BYTES
from src.shared.errors import InvalidImageException

MAX_RAW_BYTES = 5 * 1024 * 1024
MAX_PIXELS = 40_000_000
FULL_EDGE = 1024
THUMB_EDGE = 256
_ACCEPTED_FORMATS = {"JPEG", "MPO", "PNG"}
_QUALITIES = (85, 75, 65, 50)


@dataclass(frozen=True)
class ProcessedImage:
    content: bytes
    thumbnail: bytes
    width: int
    height: int
    content_type: str
    sha256: str


def _encode(image: Image.Image, quality: int) -> bytes:
    buf = io.BytesIO()
    image.save(buf, "JPEG", quality=quality, optimize=True)
    return buf.getvalue()


def process_image(raw: bytes) -> ProcessedImage:
    if not raw or len(raw) > MAX_RAW_BYTES:
        raise InvalidImageException("Image is empty or larger than 5 MB")

    try:
        with Image.open(io.BytesIO(raw)) as probe:
            if probe.format not in _ACCEPTED_FORMATS:
                raise InvalidImageException("Only JPEG and PNG images are accepted")
            width, height = probe.size
            if width * height > MAX_PIXELS:
                raise InvalidImageException("Image dimensions are too large")
            probe.load()
            image = ImageOps.exif_transpose(probe)
            if image.mode in ("RGBA", "LA", "P"):
                rgba = image.convert("RGBA")
                background = Image.new("RGB", rgba.size, (255, 255, 255))
                background.paste(rgba, mask=rgba.getchannel("A"))
                image = background
            else:
                image = image.convert("RGB")
    except InvalidImageException:
        raise
    except Exception:  # noqa: BLE001 - any Pillow decode failure is bad input, never a 500
        raise InvalidImageException("The image could not be read") from None

    image.thumbnail((FULL_EDGE, FULL_EDGE))
    content = b""
    for quality in _QUALITIES:
        content = _encode(image, quality)
        if len(content) <= MAX_STORED_BYTES:
            break
    else:
        raise InvalidImageException("Image is too detailed to store")

    thumb = image.copy()
    thumb.thumbnail((THUMB_EDGE, THUMB_EDGE))
    return ProcessedImage(
        content=content,
        thumbnail=_encode(thumb, 80),
        width=image.width,
        height=image.height,
        content_type="image/jpeg",
        sha256=hashlib.sha256(content).hexdigest(),
    )
