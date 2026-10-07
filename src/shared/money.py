def price_for_base_quantity(
    *,
    base_quantity: int,
    price_paise: int,
    priced_base_quantity: int,
) -> int:
    """Exact integer paise pricing calculation matching Flutter priceForBaseQuantity.

    Uses integer half-up rounding without binary floating point drift.
    """
    if base_quantity <= 0:
        raise ValueError("base_quantity must be positive")
    if price_paise < 0:
        raise ValueError("price_paise must not be negative")
    if priced_base_quantity <= 0:
        raise ValueError("priced_base_quantity must be positive")

    numerator = base_quantity * price_paise
    whole_paise = numerator // priced_base_quantity
    remainder = numerator % priced_base_quantity
    return whole_paise + (1 if remainder * 2 >= priced_base_quantity else 0)
