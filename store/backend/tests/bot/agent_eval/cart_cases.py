"""Hand-written cases for the cart-aware parser: a cart, a message, the expected changes.

Each case is (category, cart, message, expected items). The cart is what `for_parser`
sends. An item is (name, quantity, unit, action, line); line is the cart line for set /
increase / decrease / remove (None when the product is not in the cart) and None for add.
Labelling follows the rules in gold_cases.py, plus:
- "aur" is "more" only when that product is already in the cart, otherwise "and";
- "isko", "iska", "ye wala", "wo wala" and a bare "ek aur" point at the line marked last;
- a product already in the cart named again with an amount but no "aur" / "kar do" is add
  (the bot then asks whether to replace or add);
- "mat bhejna" / "nahi chahiye" / "hata do" is remove, even for something not in the cart.
"""

from tests.bot.agent_eval.cases import Item

Cart = list[dict[str, object]]


def _line(n: int, name: str, option: str, amount: str, last: bool = False) -> dict[str, object]:
    return {"line": n, "name": name, "option": option, "amount": amount, "last": last}


EMPTY: Cart = []
RICE: Cart = [_line(1, "Basmati Rice", "1 kg", "2 × 1 kg", last=True)]
MIX: Cart = [
    _line(1, "Basmati Rice", "1 kg", "2 × 1 kg"),
    _line(2, "Maggi Noodles", "1 packet", "3 × 1 packet"),
    _line(3, "Amul Milk", "1 l", "1 × 1 l", last=True),
]
LOOSE: Cart = [
    _line(1, "Sugar", "per kg", "1 kg"),
    _line(2, "Potato", "per kg", "2 kg", last=True),
]
BIG: Cart = [
    _line(1, "Aashirvaad Atta", "5 kg", "1 × 5 kg"),
    _line(2, "Toor Dal", "1 kg", "1 × 1 kg"),
    _line(3, "Fortune Sunflower Oil", "1 l", "2 × 1 l"),
    _line(4, "Eggs", "12 eggs", "1 × 12 eggs", last=True),
]

CartCase = tuple[str, Cart, str, list[Item]]

CART_CASES: list[CartCase] = [
    # --- set: change a line to exactly this amount ---
    ("set", MIX, "maggi 5 packet kar do", [("maggi", 5, "pc", "set", 2)]),
    ("set", MIX, "doodh 2 litre kar dena", [("milk", 2, "l", "set", 3)]),
    ("set", RICE, "chawal 3 kg kar do", [("rice", 3, "kg", "set", 1)]),
    ("set", LOOSE, "aloo 3 kilo kar do", [("potato", 3, "kg", "set", 2)]),
    ("set", LOOSE, "cheeni aadha kilo kar do", [("sugar", 0.5, "kg", "set", 1)]),
    ("set", BIG, "atta 10 kg kar do", [("flour", 10, "kg", "set", 1)]),
    ("set", BIG, "tel ko 3 litre karo", [("oil", 3, "l", "set", 3)]),
    ("set", MIX, "मैगी 4 पैकेट कर दो", [("maggi", 4, "pc", "set", 2)]),
    ("set", LOOSE, "आलू दो किलो कर दो", [("potato", 2, "kg", "set", 2)]),
    ("set", MIX, "make the milk 2 litres", [("milk", 2, "l", "set", 3)]),
    ("set", BIG, "change dal to 2 kg", [("dal", 2, "kg", "set", 2)]),
    ("set", RICE, "rice sirf 1 kg rakho", [("rice", 1, "kg", "set", 1)]),
    # --- increase: more of a line ---
    ("increase", RICE, "2 kg aur chawal", [("rice", 2, "kg", "increase", 1)]),
    ("increase", MIX, "do packet aur maggi", [("maggi", 2, "pc", "increase", 2)]),
    ("increase", LOOSE, "500 g aur aloo", [("potato", 500, "g", "increase", 2)]),
    ("increase", LOOSE, "cheeni 250 g aur daal do", [("sugar", 250, "g", "increase", 1)]),
    ("increase", BIG, "ek dozen ande aur", [("eggs", 12, "pc", "increase", 4)]),
    ("increase", BIG, "ek litre aur tel bhejna", [("oil", 1, "l", "increase", 3)]),
    ("increase", MIX, "add 1 more litre of milk", [("milk", 1, "l", "increase", 3)]),
    ("increase", RICE, "चावल 1 किलो और", [("rice", 1, "kg", "increase", 1)]),
    ("increase", MIX, "3 aur maggi", [("maggi", 3, None, "increase", 2)]),
    ("increase", LOOSE, "aloo thoda aur 1 kg", [("potato", 1, "kg", "increase", 2)]),
    # --- decrease: less of a line ---
    ("decrease", RICE, "chawal 1 kg kam kar do", [("rice", 1, "kg", "decrease", 1)]),
    ("decrease", MIX, "maggi 2 packet kam karo", [("maggi", 2, "pc", "decrease", 2)]),
    ("decrease", LOOSE, "aloo aadha kilo kam", [("potato", 0.5, "kg", "decrease", 2)]),
    ("decrease", LOOSE, "cheeni 200 g kam kar dena", [("sugar", 200, "g", "decrease", 1)]),
    ("decrease", BIG, "tel ek litre kam", [("oil", 1, "l", "decrease", 3)]),
    ("decrease", BIG, "atta 5 kg kam karo", [("flour", 5, "kg", "decrease", 1)]),
    ("decrease", MIX, "ek maggi kam kar do", [("maggi", 1, None, "decrease", 2)]),
    ("decrease", MIX, "मैगी एक पैकेट कम करो", [("maggi", 1, "pc", "decrease", 2)]),
    ("decrease", LOOSE, "reduce potato by 500 g", [("potato", 500, "g", "decrease", 2)]),
    ("decrease", RICE, "1 kilo chawal kam", [("rice", 1, "kg", "decrease", 1)]),
    # --- remove: take a line out ---
    ("remove", MIX, "maggi hata do", [("maggi", None, None, "remove", 2)]),
    ("remove", MIX, "doodh nahi chahiye ab", [("milk", None, None, "remove", 3)]),
    ("remove", LOOSE, "cheeni remove karo", [("sugar", None, None, "remove", 1)]),
    ("remove", BIG, "dal hatao", [("dal", None, None, "remove", 2)]),
    ("remove", BIG, "ande mat bhejna", [("eggs", None, None, "remove", 4)]),
    ("remove", RICE, "chawal cancel kar do", [("rice", None, None, "remove", 1)]),
    ("remove", MIX, "मैगी हटा दो", [("maggi", None, None, "remove", 2)]),
    ("remove", LOOSE, "remove the potatoes", [("potato", None, None, "remove", 2)]),
    ("remove", BIG, "tel wala hata do", [("oil", None, None, "remove", 3)]),
    ("remove", MIX, "milk nahi lena", [("milk", None, None, "remove", 3)]),
    # --- several changes in one message ---
    (
        "mixed",
        MIX,
        "maggi hata do aur doodh 2 litre kar do",
        [("maggi", None, None, "remove", 2), ("milk", 2, "l", "set", 3)],
    ),
    (
        "mixed",
        LOOSE,
        "aloo 1 kg kam karo aur 500 g cheeni aur",
        [("potato", 1, "kg", "decrease", 2), ("sugar", 500, "g", "increase", 1)],
    ),
    (
        "mixed",
        BIG,
        "dal hatao, 2 kg besan add karo",
        [("dal", None, None, "remove", 2), ("besan", 2, "kg", "add", None)],
    ),
    (
        "mixed",
        RICE,
        "chawal 1 kg kar do aur 2 packet maggi bhej do",
        [("rice", 1, "kg", "set", 1), ("maggi", 2, "pc", "add", None)],
    ),
    (
        "mixed",
        MIX,
        "doodh nahi chahiye, 1 kg chini bhejo",
        [("milk", None, None, "remove", 3), ("sugar", 1, "kg", "add", None)],
    ),
    (
        "mixed",
        BIG,
        "ande hata do aur tel 1 litre kam",
        [("eggs", None, None, "remove", 4), ("oil", 1, "l", "decrease", 3)],
    ),
    (
        "mixed",
        LOOSE,
        "aloo remove karo aur 2 kg pyaaz do",
        [("potato", None, None, "remove", 2), ("onion", 2, "kg", "add", None)],
    ),
    (
        "mixed",
        MIX,
        "maggi 1 kam, chawal 1 kg aur",
        [("maggi", 1, None, "decrease", 2), ("rice", 1, "kg", "increase", 1)],
    ),
    # --- "aur" meaning "and": products not in the cart ---
    (
        "aur_and",
        RICE,
        "doodh aur makhan",
        [("milk", None, None, "add", None), ("butter", None, None, "add", None)],
    ),
    (
        "aur_and",
        MIX,
        "atta aur dal bhi chahiye",
        [("flour", None, None, "add", None), ("dal", None, None, "add", None)],
    ),
    (
        "aur_and",
        LOOSE,
        "1 kg pyaaz aur 1 kg tamatar",
        [("onion", 1, "kg", "add", None), ("tomato", 1, "kg", "add", None)],
    ),
    (
        "aur_and",
        BIG,
        "namak aur haldi bhejna",
        [("salt", None, None, "add", None), ("turmeric", None, None, "add", None)],
    ),
    (
        "aur_and",
        RICE,
        "bread aur ande bhi",
        [("bread", None, None, "add", None), ("eggs", None, None, "add", None)],
    ),
    (
        "aur_and",
        EMPTY,
        "chawal aur dal",
        [("rice", None, None, "add", None), ("dal", None, None, "add", None)],
    ),
    # --- "aur" meaning "more": the product is already in the cart ---
    ("aur_more", RICE, "aur 1 kg chawal", [("rice", 1, "kg", "increase", 1)]),
    ("aur_more", MIX, "aur do maggi", [("maggi", 2, None, "increase", 2)]),
    ("aur_more", LOOSE, "aur aadha kilo aloo", [("potato", 0.5, "kg", "increase", 2)]),
    ("aur_more", BIG, "aur ek dozen ande chahiye", [("eggs", 12, "pc", "increase", 4)]),
    ("aur_more", MIX, "aur ek litre doodh", [("milk", 1, "l", "increase", 3)]),
    ("aur_more", BIG, "dal aur 1 kg", [("dal", 1, "kg", "increase", 2)]),
    # --- pronouns: the line marked last ---
    ("pronoun", MIX, "isko 2 kar do", [("milk", 2, None, "set", 3)]),
    ("pronoun", MIX, "isme ek aur", [("milk", 1, None, "increase", 3)]),
    ("pronoun", LOOSE, "ise 1 kg kam karo", [("potato", 1, "kg", "decrease", 2)]),
    ("pronoun", BIG, "ye wala hata do", [("eggs", None, None, "remove", 4)]),
    ("pronoun", RICE, "isko 5 kg kar do", [("rice", 5, "kg", "set", 1)]),
    ("pronoun", MIX, "ek aur", [("milk", 1, None, "increase", 3)]),
    ("pronoun", BIG, "iska ek aur", [("eggs", 1, None, "increase", 4)]),
    ("pronoun", LOOSE, "wo wala hatao", [("potato", None, None, "remove", 2)]),
    # --- a change for something that is not in the cart ---
    ("not_in_cart", RICE, "maggi hata do", [("maggi", None, None, "remove", None)]),
    ("not_in_cart", LOOSE, "doodh 2 litre kar do", [("milk", 2, "l", "set", None)]),
    ("not_in_cart", EMPTY, "chawal hata do", [("rice", None, None, "remove", None)]),
    ("not_in_cart", MIX, "dal 1 kg kam karo", [("dal", 1, "kg", "decrease", None)]),
    ("not_in_cart", BIG, "ghee nahi chahiye", [("ghee", None, None, "remove", None)]),
    (
        "not_in_cart",
        EMPTY,
        "5 kg aloo bhejo, pyaaz mat dena",
        [("potato", 5, "kg", "add", None), ("onion", None, None, "remove", None)],
    ),
    # --- the product is already in the cart, named again with an amount: add ---
    ("duplicate_add", RICE, "2 kg chawal", [("rice", 2, "kg", "add", None)]),
    ("duplicate_add", MIX, "3 packet maggi", [("maggi", 3, "pc", "add", None)]),
    ("duplicate_add", LOOSE, "1 kg aloo", [("potato", 1, "kg", "add", None)]),
    ("duplicate_add", BIG, "ek litre tel", [("oil", 1, "l", "add", None)]),
    ("duplicate_add", MIX, "1 litre doodh bhej do", [("milk", 1, "l", "add", None)]),
    ("duplicate_add", BIG, "atta 5 kg", [("flour", 5, "kg", "add", None)]),
    # --- new products with a cart already present ---
    ("add", MIX, "2 kg aloo bhi bhejna", [("potato", 2, "kg", "add", None)]),
    ("add", LOOSE, "ek packet maggi", [("maggi", 1, "pc", "add", None)]),
    (
        "add",
        BIG,
        "500 g paneer aur 1 bread",
        [("paneer", 500, "g", "add", None), ("bread", 1, None, "add", None)],
    ),
    ("add", RICE, "मुझे दो लीटर दूध भी चाहिए", [("milk", 2, "l", "add", None)]),
]
