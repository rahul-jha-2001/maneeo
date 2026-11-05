"""Map a BotCatalogue (backend) to the graph's catalogue views."""

from typing import Literal

from maneeo_bot.agent.catalog_view import OptionView, ProductView
from maneeo_bot.api_types import BotCatalogue

Unit = Literal["piece", "gram", "millilitre"]


def to_product_views(cat: BotCatalogue) -> list[ProductView]:
    views: list[ProductView] = []
    for product in cat.products:
        available = product.available_base_quantity
        views.append(
            ProductView(
                id=product.id,
                name=product.name,
                in_stock=available > 0,
                options=tuple(
                    OptionView(
                        id=option.id,
                        label=option.label,
                        price_paise=option.price_paise,
                        kind=option.kind,  # type: ignore[arg-type]
                        base_units_per_input_unit=option.base_units_per_input_unit,
                        priced_base_quantity=option.priced_base_quantity,
                    )
                    for option in product.options
                ),
                base_unit=product.base_unit,  # type: ignore[arg-type]
                available_base_quantity=available,
            )
        )
    return views
