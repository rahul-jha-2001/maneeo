"""The bot's catalogue: active products, active options, and available stock."""

import uuid

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from src.bot.retail.schemas import BotCatalogue, BotOption, BotProduct
from src.catalog.models import Product, SellingOption
from src.orders.committed import available_by_product
from src.sync.models import StoreSyncState

INITIAL_REVISION = 1


async def load_revisions(db: AsyncSession, store_id: uuid.UUID) -> tuple[int, int]:
    """Return ``(catalog_revision, stock_revision)``; a store without a row is fresh."""
    state = await db.scalar(select(StoreSyncState).where(StoreSyncState.store_id == store_id))
    if state is None:
        return INITIAL_REVISION, INITIAL_REVISION
    return state.catalog_revision, state.stock_revision


async def load_bot_catalogue(db: AsyncSession, store_id: uuid.UUID) -> BotCatalogue:
    catalog_revision, stock_revision = await load_revisions(db, store_id)

    products = (
        await db.scalars(
            select(Product)
            .options(selectinload(Product.selling_options))
            .where(Product.store_id == store_id, Product.is_active.is_(True))
            .order_by(Product.name)
        )
    ).all()

    live: list[tuple[Product, list[SellingOption]]] = []
    for product in products:
        options = sorted(
            (option for option in product.selling_options if option.is_active),
            key=lambda option: (option.sort_order, str(option.id)),
        )
        if options:
            live.append((product, options))

    available = await available_by_product(
        db, store_id=store_id, product_ids=[product.id for product, _ in live]
    )

    return BotCatalogue(
        catalog_revision=catalog_revision,
        stock_revision=stock_revision,
        products=[
            BotProduct(
                id=product.id,
                name=product.name,
                base_unit=product.base_unit,
                available_base_quantity=max(0, available.get(product.id, 0)),
                options=[
                    BotOption(
                        id=option.id,
                        label=option.label,
                        kind=option.kind,
                        price_paise=option.price_paise,
                        base_units_per_input_unit=option.base_units_per_input_unit,
                        priced_base_quantity=option.priced_base_quantity,
                    )
                    for option in options
                ],
            )
            for product, options in live
        ],
    )
