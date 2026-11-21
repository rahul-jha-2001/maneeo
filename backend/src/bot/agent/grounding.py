"""Check the model's items against the customer's own words.

The model returns, for each item, the words it read (``said``). Code then decides what
to trust: an item whose words are not in the message is dropped, and a quantity or unit
is kept only when the customer actually wrote one. This is what stops the model from
turning "@kg chawal" into 1 kg, or "500 g" into 0.5.
"""

import re
import unicodedata
from collections import Counter
from collections.abc import Callable
from decimal import Decimal

_DIGIT_LETTER_BOUNDARY = re.compile(r"(?<=\d)(?=[^\d\s.\-])|(?<=[^\d\s.\-])(?=\d)")
_NUMBER = re.compile(r"\d+(?:\.\d+)?")


def _between(text: str, i: int, test: Callable[[str], bool]) -> bool:
    return 0 < i < len(text) - 1 and test(text[i - 1]) and test(text[i + 1])


def tokens(text: str) -> list[str]:
    """Lowercase words and numbers, in any script.

    "500g" splits into "500" and "g"; hyphenated names such as "parle-g" stay whole.
    """
    text = unicodedata.normalize("NFKC", text).lower()
    chars: list[str] = []
    for i, ch in enumerate(text):
        if ch.isdecimal():
            chars.append(str(unicodedata.decimal(ch)))  # Devanagari digits too
        elif ch == "₹":
            chars.append(" rs ")
        elif unicodedata.category(ch)[0] in "LMN":  # letters, vowel signs, numerals
            chars.append(ch)
        elif (ch == "." and _between(text, i, str.isdecimal)) or (
            ch == "-" and _between(text, i, str.isalnum)
        ):
            chars.append(ch)
        else:
            chars.append(" ")
    return _DIGIT_LETTER_BOUNDARY.sub(" ", "".join(chars)).split()


def _keyed(words: dict[str, str] | dict[str, Decimal]) -> dict[str, str | Decimal]:
    """Normalise dictionary keys exactly as message text is normalised."""
    return {" ".join(tokens(k)): v for k, v in words.items()}


_NUMBER_WORDS = _keyed(
    {
        **dict.fromkeys(["aadha", "adha", "aadhaa", "half", "आधा"], Decimal("0.5")),
        **dict.fromkeys(["dedh", "derh", "डेढ़", "डेढ"], Decimal("1.5")),
        **dict.fromkeys(["dhai", "ढाई"], Decimal("2.5")),
        **dict.fromkeys(["ek", "one", "एक"], Decimal(1)),
        **dict.fromkeys(["do", "two", "दो"], Decimal(2)),
        **dict.fromkeys(["teen", "three", "तीन"], Decimal(3)),
        **dict.fromkeys(["char", "chaar", "four", "चार"], Decimal(4)),
        **dict.fromkeys(["paanch", "panch", "five", "पांच", "पाँच"], Decimal(5)),
        **dict.fromkeys(["chhe", "six", "छह"], Decimal(6)),
        **dict.fromkeys(["saat", "seven", "सात"], Decimal(7)),
        **dict.fromkeys(["aath", "eight", "आठ"], Decimal(8)),
        **dict.fromkeys(["nau", "nine", "नौ"], Decimal(9)),
        **dict.fromkeys(["das", "ten", "दस"], Decimal(10)),
    }
)
# A pao is a quarter kilo: "ek pao" is 0.25 kg, "do pao" 0.5 kg. With its own unit word
# ("pav litre") it is a quarter of that unit.
_PAO = set(_keyed(dict.fromkeys(["paav", "pav", "pao", "paao", "पाव"], "")))
_QUARTER = Decimal("0.25")
# Words that stand for a fixed count of pieces: a dozen is 12, a joda (pair) is 2.
_MULTIPLES: dict[str, int] = {
    " ".join(tokens(k)): v
    for keys, v in (
        (["dozen", "dozens", "darjan", "darjen", "दर्जन"], 12),
        (["joda", "jodi", "jode", "jora", "jori", "जोड़ा", "जोड़ी"], 2),
    )
    for k in keys
}
# "20 ka dhaniya", "50 ki mirchi": a number followed by ka / ki / ke is money.
_OF = set(_keyed(dict.fromkeys(["ka", "ki", "ke", "का", "की", "के"], "")))
_UNIT_WORDS = _keyed(
    {
        **dict.fromkeys(
            ["kg", "kgs", "kilo", "kilos", "kilogram", "kilograms", "किलो", "केजी"], "kg"
        ),
        **dict.fromkeys(["g", "gm", "gms", "gram", "grams", "gramme", "ग्राम"], "g"),
        **dict.fromkeys(
            ["l", "ltr", "ltrs", "litre", "litres", "liter", "liters", "लीटर", "लिटर"], "l"
        ),
        **dict.fromkeys(["ml", "mls", "millilitre", "milliliter", "मिली", "एमएल"], "ml"),
        **dict.fromkeys(
            [
                "pc", "pcs", "piece", "pieces", "packet", "packets", "pkt", "pkts",
                "pack", "packs", "पैकेट", "पीस", "dozen", "dozens", "darjan", "दर्जन",
                # what a kirana customer calls a piece: a paper sachet, a pouch, a box or
                # tin, a bottle, a piece (UP/Bihar), a bunch of greens, a bunch of fruit
                "pudiya", "pudi", "puriya", "पुड़िया", "पुडिया", "thaili", "thaila", "थैली",
                "dabba", "dibba", "dabbe", "डब्बा", "डिब्बा", "botal", "bottle", "bottles",
                "बोतल", "nag", "नग", "gaddi", "गड्डी", "guchha", "guchchha", "gucha",
                "गुच्छा", "joda", "jodi", "jode", "jora", "jori", "जोड़ा", "जोड़ी",
            ],
            "pc",
        ),
        **dict.fromkeys(
            ["rs", "rupaye", "rupay", "rupaiye", "rupee", "rupees", "rupiya", "rupya",
             "रुपये", "रुपए", "रुपया", "रु"],
            "rs",
        ),
    }
)  # fmt: skip


# sava / saadhe / paune adjust the number after them: "paune do" is 1.75, never 2.
# On their own, "sava kilo" is 1.25 and "paune kilo" is 0.75.
_MODIFIERS: dict[str, tuple[Decimal, Decimal | None]] = {
    " ".join(tokens(k)): v
    for keys, v in (
        (["sava", "sawa", "savaa", "sawaa", "सवा"], (Decimal("0.25"), Decimal("1.25"))),
        (["saadhe", "sadhe", "sade", "saade", "साढ़े", "साढे"], (Decimal("0.5"), None)),
        (
            ["paune", "pone", "paun", "paone", "pauna", "पौने", "पौना"],
            (Decimal("-0.25"), Decimal("0.75")),
        ),
    )
    for k in keys
}


def _value(word: str) -> Decimal | None:
    if _NUMBER.fullmatch(word):
        return Decimal(word)
    value = _NUMBER_WORDS.get(word)
    return value if isinstance(value, Decimal) else None


def _quantities(words: list[str]) -> set[Decimal]:
    found: set[Decimal] = set()
    i = 0
    while i < len(words):
        if words[i] in _MODIFIERS:
            delta, alone = _MODIFIERS[words[i]]
            following = _value(words[i + 1]) if i + 1 < len(words) else None
            if following is not None:
                found.add(following + delta)
                i += 2  # the bare number is not a candidate on its own
                continue
            if alone is not None:
                found.add(alone)
        elif words[i] in _PAO:
            found.add(_QUARTER)
        elif (value := _value(words[i])) is not None:
            if i + 1 < len(words) and words[i + 1] in _PAO:
                found.add(value * _QUARTER)  # "do pao": two quarters, never 2
                i += 2
                continue
            found.add(value)
        i += 1
    for word in words:
        if word in _MULTIPLES:  # "3 dozen" can mean 3 or 36: keep both candidates
            size = Decimal(_MULTIPLES[word])
            found = {n * size for n in found} | found if found else {size}
    return found


def is_amount_word(word: str) -> bool:
    """A number, a unit or an amount word ("2", "kg", "aadha", "pao", "dozen", "ka")."""
    return (
        _value(word) is not None
        or word in _UNIT_WORDS
        or word in _MULTIPLES
        or word in _PAO
        or word in _MODIFIERS
        or word in _OF
    )


# unit -> (base unit, base units per one of it), to compare "1 kilo" with a "1 kg" size
_BASE: dict[str, tuple[str, int]] = {"kg": ("g", 1000), "g": ("g", 1), "l": ("ml", 1000),
                                     "ml": ("ml", 1)}  # fmt: skip


def names_size(said: str, label: str, product_name: str) -> bool:
    """The customer's words name this size: by its own words ("pack of 10") or by its
    amount ("1 kilo" is the "1 kg" size, "aadha kilo" the "500 g" one). A word of the
    product's own name ("cigarette" in "Gold Flake Kings Cigarette") names no size."""
    said_words = tokens(said)
    label_words = tokens(label)
    own = set(label_words) - set(tokens(product_name)) - {"of"}
    if {w for w in own if _value(w) is None} & set(said_words):
        return True
    label_units = written_units(label_words)
    if len(label_units) != 1 or (label_unit := next(iter(label_units))) not in _BASE:
        return False
    base, factor = _BASE[label_unit]
    wanted = {q * factor for q in _quantities(label_words)}
    for unit in written_units(said_words):
        if unit in _BASE and _BASE[unit][0] == base:
            if {q * _BASE[unit][1] for q in _quantities(said_words)} & wanted:
                return True
    return False


def written_units(words: list[str]) -> set[str]:
    """The units the words name. With no unit word: a pao is a quarter kilo, and a number
    followed by ka / ki / ke ("20 ki mirchi") is money."""
    units = {u for w in words if isinstance(u := _UNIT_WORDS.get(w), str)}
    if units:
        return units
    if any(w in _PAO for w in words):
        return {"kg"}
    if any(_value(w) is not None and nxt in _OF for w, nxt in zip(words, words[1:], strict=False)):
        return {"rs"}
    return units


def _as_decimal(value: float | None) -> Decimal | None:
    if value is None or value <= 0:
        return None
    return Decimal(int(value)) if value == int(value) else Decimal(str(value))


def _outside_name(said_words: list[str], name: str) -> list[str]:
    """The said words without those that spell the product name with the word before them:
    in "2 parle G" for "parle-g" the G is the name, not grams; in "500 g parle-g" it is
    grams."""
    name_words = tokens(name)
    pairs = set(zip(name_words, name_words[1:], strict=False))
    joined = set(name_words)
    return [
        w
        for i, w in enumerate(said_words)
        if not (i and ((said_words[i - 1], w) in pairs or f"{said_words[i - 1]}-{w}" in joined))
    ]


def ground(
    message: str, said: str, quantity: float | None, unit: str | None, *, name: str = ""
) -> tuple[Decimal | None, str | None] | None:
    """Return the trusted (quantity, unit), or ``None`` when the item is not in the message."""
    said_words = tokens(said)
    if not said_words or Counter(said_words) - Counter(tokens(message)):
        return None

    written = _quantities(said_words)
    claimed = _as_decimal(quantity)
    trusted_quantity: Decimal | None = None
    for candidate in (claimed, None if claimed is None else claimed * 1000):
        # the second candidate catches the model converting "500 g" to 0.5
        match = next((w for w in written if w == candidate), None)
        if match is not None:
            trusted_quantity = match
            break
    # Any other disagreement stays None: the bot should ask, not pick a number.

    units = written_units(_outside_name(said_words, name))
    if unit in units:
        trusted_unit = unit
    elif len(units) == 1:
        trusted_unit = next(iter(units))
    else:
        trusted_unit = None
    return trusted_quantity, trusted_unit
