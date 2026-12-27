"""Turns an uploaded photo into a small JPEG that carries nothing but its pixels."""

import io
import threading

from PIL import Image, ImageOps

from src.shared.config import get_settings
from src.shared.errors import PayloadTooLarge, Unprocessable, UnsupportedMediaType

MAX_PIXELS = 40_000_000
MAX_SIDE = 1600
JPEG_QUALITY = 85
_FORMATS = ("JPEG", "PNG", "WEBP")
# A 40 megapixel picture takes over 100 MB to decode and the server is small.
_decoding = threading.BoundedSemaphore(2)


def check_size(size: int) -> None:
    limit = get_settings().MAX_UPLOAD_BYTES
    if size > limit:
        raise PayloadTooLarge("file_too_large", "This file is too big", {"max_bytes": limit})


def to_clean_jpeg(data: bytes) -> bytes:
    check_size(len(data))
    try:
        with _decoding, Image.open(io.BytesIO(data), formats=_FORMATS) as source:
            if source.width * source.height > MAX_PIXELS:
                raise _too_many_pixels()
            upright = ImageOps.exif_transpose(source)
            if "A" in upright.mode or "transparency" in upright.info:
                layered = upright.convert("RGBA")
                flat = Image.new("RGB", layered.size, (255, 255, 255))
                flat.paste(layered, mask=layered.getchannel("A"))
            else:
                flat = upright.convert("RGB")
            flat.thumbnail((MAX_SIDE, MAX_SIDE), Image.Resampling.LANCZOS)
            # A new image has no info, so no location, comment or profile can follow.
            clean = Image.new("RGB", flat.size)
            clean.paste(flat)
            out = io.BytesIO()
            clean.save(out, format="JPEG", quality=JPEG_QUALITY, optimize=True)
            return out.getvalue()
    except Image.DecompressionBombError:
        raise _too_many_pixels() from None
    except (OSError, ValueError, SyntaxError):
        raise UnsupportedMediaType(
            "unsupported_file_type", "Send a JPEG, PNG or WebP photo"
        ) from None


def _too_many_pixels() -> Unprocessable:
    return Unprocessable("image_too_large", "This photo has too many pixels")
