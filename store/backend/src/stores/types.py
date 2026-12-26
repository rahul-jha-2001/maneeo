from typing import Literal

type StoreType = Literal[
    "kirana_grocery",
    "pharmacy",
    "stationery",
    "hardware",
    "clothing",
    "electronics_mobile",
    "food_beverage",
    "general_retail",
]

type StockPolicy = Literal[
    "allow",
    "warn",
    "block",
]
