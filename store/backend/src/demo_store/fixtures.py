import hashlib
from dataclasses import dataclass
from pathlib import Path

from pydantic import BaseModel, ConfigDict


class DemoCatalogSource(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    name: str
    license: str
    license_url: str
    attribution: str


class DemoSourceProduct(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    barcode: str
    name: str
    brand: str
    pack: str
    category: str
    source: str
    source_record_url: str


class DemoCatalogDocument(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    schema_version: int
    fetched_on: str
    notes: str
    sources: dict[str, DemoCatalogSource]
    products: tuple[DemoSourceProduct, ...]


class DemoImageRecord(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    barcode: str
    source_url: str


class DemoMissingImageRecord(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    barcode: str
    reason: str


class DemoImageManifestDocument(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    schema_version: int
    fetched_on: str
    license: str
    license_information_url: str
    attribution: str
    images: tuple[DemoImageRecord, ...]
    missing: tuple[DemoMissingImageRecord, ...]


@dataclass(frozen=True)
class DemoSourceImage:
    barcode: str
    path: Path
    source_url: str


@dataclass(frozen=True)
class DemoSourceFixture:
    products: tuple[DemoSourceProduct, ...]
    images: dict[str, DemoSourceImage]
    missing_image_barcodes: frozenset[str]
    database_attributions: tuple[str, ...]
    image_attribution: str


def _valid_gtin(code: str) -> bool:
    if not code.isdigit() or not 8 <= len(code) <= 14:
        return False
    weighted_sum = sum(
        int(digit) * (3 if (len(code) - 1 - index) % 2 else 1)
        for index, digit in enumerate(code[:-1])
    )
    return (10 - weighted_sum % 10) % 10 == int(code[-1])


def _load_checksums(path: Path) -> dict[str, str]:
    checksums: dict[str, str] = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        digest, filename = line.split(maxsplit=1)
        checksums[Path(filename).name] = digest
    return checksums


def load_demo_source_fixture(root: Path | None = None) -> DemoSourceFixture:
    fixture_root = root or Path(__file__).resolve().parent
    catalog = DemoCatalogDocument.model_validate_json(
        (fixture_root / "catalog.json").read_text(encoding="utf-8")
    )
    manifest = DemoImageManifestDocument.model_validate_json(
        (fixture_root / "image_manifest.json").read_text(encoding="utf-8")
    )
    if catalog.schema_version != 1 or manifest.schema_version != 1:
        raise ValueError("Unsupported Demo Shop fixture schema")

    product_barcodes = [product.barcode for product in catalog.products]
    if len(product_barcodes) != len(set(product_barcodes)):
        raise ValueError("Demo Shop product barcodes must be unique")
    if not all(_valid_gtin(barcode) for barcode in product_barcodes):
        raise ValueError("Demo Shop contains an invalid GTIN")
    if any(product.source not in catalog.sources for product in catalog.products):
        raise ValueError("Demo Shop product references an unknown source")

    image_records = {record.barcode: record for record in manifest.images}
    if len(image_records) != len(manifest.images):
        raise ValueError("Demo Shop image barcodes must be unique")
    missing = frozenset(record.barcode for record in manifest.missing)
    if len(missing) != len(manifest.missing):
        raise ValueError("Demo Shop missing-image barcodes must be unique")
    if set(image_records).isdisjoint(missing) is False:
        raise ValueError("A Demo Shop product cannot have and miss an image")
    if set(image_records) | missing != set(product_barcodes):
        raise ValueError("Every Demo Shop product must have an image or omission reason")

    image_directory = fixture_root / "images"
    checksums = _load_checksums(image_directory / "SHA256SUMS")
    expected_files = {f"{barcode}.jpg" for barcode in image_records}
    if set(checksums) != expected_files:
        raise ValueError("Demo Shop checksum file does not match the image manifest")

    images: dict[str, DemoSourceImage] = {}
    for barcode, record in image_records.items():
        path = image_directory / f"{barcode}.jpg"
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        if digest != checksums[path.name]:
            raise ValueError(f"Demo Shop image checksum mismatch: {path.name}")
        images[barcode] = DemoSourceImage(
            barcode=barcode,
            path=path,
            source_url=record.source_url,
        )

    return DemoSourceFixture(
        products=catalog.products,
        images=images,
        missing_image_barcodes=missing,
        database_attributions=tuple(source.attribution for source in catalog.sources.values()),
        image_attribution=manifest.attribution,
    )
