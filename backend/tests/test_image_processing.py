import io

import pytest
from PIL import Image

from src.catalog.image_processing import process_image
from src.shared.errors import InvalidImageException


def _jpeg(size: tuple[int, int] = (800, 600), exif_orientation: int | None = None) -> bytes:
    img = Image.new("RGB", size, (200, 30, 30))
    buf = io.BytesIO()
    if exif_orientation is not None:
        exif = Image.Exif()
        exif[0x0112] = exif_orientation
        img.save(buf, "JPEG", exif=exif)
    else:
        img.save(buf, "JPEG")
    return buf.getvalue()


def test_valid_jpeg_is_reencoded_and_thumbnailed() -> None:
    result = process_image(_jpeg((2000, 1500)))
    assert result.content_type == "image/jpeg"
    assert max(result.width, result.height) == 1024
    assert len(result.content) <= 524288
    thumb = Image.open(io.BytesIO(result.thumbnail))
    assert max(thumb.size) <= 256
    assert len(result.sha256) == 64


def test_same_input_gives_same_hash() -> None:
    raw = _jpeg()
    assert process_image(raw).sha256 == process_image(raw).sha256


def test_png_with_alpha_becomes_opaque_jpeg() -> None:
    buf = io.BytesIO()
    Image.new("RGBA", (300, 300), (255, 0, 0, 0)).save(buf, "PNG")
    result = process_image(buf.getvalue())
    out = Image.open(io.BytesIO(result.content))
    assert out.format == "JPEG"
    assert out.mode == "RGB"


def test_exif_is_stripped_and_orientation_applied() -> None:
    result = process_image(_jpeg((400, 200), exif_orientation=6))
    out = Image.open(io.BytesIO(result.content))
    assert not out.getexif()
    assert out.size == (200, 400)  # rotated upright


@pytest.mark.parametrize("raw", [b"", b"not an image", b"\xff\xd8\xff\xe0truncated"])
def test_garbage_is_rejected(raw: bytes) -> None:
    with pytest.raises(InvalidImageException):
        process_image(raw)


def test_unsupported_format_is_rejected() -> None:
    buf = io.BytesIO()
    Image.new("RGB", (50, 50)).save(buf, "GIF")
    with pytest.raises(InvalidImageException):
        process_image(buf.getvalue())


def test_too_many_pixels_is_rejected_before_decoding() -> None:
    buf = io.BytesIO()
    Image.new("1", (7000, 7000)).save(buf, "PNG")  # 49M pixels, tiny file
    with pytest.raises(InvalidImageException):
        process_image(buf.getvalue())
