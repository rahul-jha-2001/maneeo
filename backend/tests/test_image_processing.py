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


def _png(size: tuple[int, int] = (64, 64)) -> bytes:
    buf = io.BytesIO()
    Image.new("RGB", size, (10, 120, 200)).save(buf, "PNG")
    return buf.getvalue()


def test_png_with_corrupt_idat_is_rejected() -> None:
    raw = bytearray(_png())
    idat = raw.index(b"IDAT")
    for i in range(idat + 4, min(idat + 24, len(raw) - 16)):
        raw[i] = 0xFF
    with pytest.raises(InvalidImageException):
        process_image(bytes(raw))


def test_png_with_broken_chunk_is_rejected() -> None:
    raw = _png()
    broken = raw[:33] + b"\x00\x00\x00\x05junkX" + raw[33:60]
    with pytest.raises(InvalidImageException):
        process_image(broken)


def test_truncated_jpeg_with_valid_header_is_rejected() -> None:
    raw = _jpeg((800, 600))
    with pytest.raises(InvalidImageException):
        process_image(raw[: len(raw) // 3])


def test_decompression_bomb_is_rejected() -> None:
    buf = io.BytesIO()
    Image.new("1", (15000, 15000)).save(buf, "PNG")  # 225M pixels
    with pytest.raises(InvalidImageException):
        process_image(buf.getvalue())


def test_input_over_5mb_is_rejected() -> None:
    with pytest.raises(InvalidImageException):
        process_image(b"\xff\xd8\xff" + b"0" * (5 * 1024 * 1024 + 1))


def test_mpo_is_accepted() -> None:
    buf = io.BytesIO()
    img = Image.new("RGB", (120, 80), (1, 2, 3))
    img.save(buf, "MPO", save_all=True, append_images=[Image.new("RGB", (120, 80))])
    raw = buf.getvalue()
    assert Image.open(io.BytesIO(raw)).format == "MPO"
    result = process_image(raw)
    assert Image.open(io.BytesIO(result.content)).format == "JPEG"
