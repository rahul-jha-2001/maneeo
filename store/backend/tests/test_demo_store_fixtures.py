from src.catalog.image_processing import process_image
from src.demo_store.fixtures import load_demo_source_fixture


def test_demo_source_fixture_is_complete_and_processable() -> None:
    fixture = load_demo_source_fixture()

    assert len(fixture.products) == 32
    assert len({product.barcode for product in fixture.products}) == 32
    assert len(fixture.images) == 27
    assert len(fixture.missing_image_barcodes) == 5
    assert set(fixture.images) | fixture.missing_image_barcodes == {
        product.barcode for product in fixture.products
    }
    assert set(fixture.images).isdisjoint(fixture.missing_image_barcodes)
    assert fixture.database_attributions == (
        "Contains information from Open Food Facts, made available under the "
        "Open Database License.",
        "Contains information from Open Products Facts, made available under the "
        "Open Database License.",
    )
    assert fixture.image_attribution == (
        "Product images contributed by the Open Food Facts and Open Products Facts communities."
    )

    for image in fixture.images.values():
        assert image.path.read_bytes()
        process_image(image.path.read_bytes())
