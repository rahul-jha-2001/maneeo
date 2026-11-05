import uuid

from maneeo_bot.agent.catalog_view import OptionView, ProductView
from maneeo_bot.agent.matcher import MAX_CANDIDATES, match_product


def _p(name: str, in_stock: bool = True) -> ProductView:
    return ProductView(uuid.uuid4(), name, in_stock, (OptionView(uuid.uuid4(), "1 kg", 9000),))


CATALOGUE = [
    _p("Basmati Rice"),
    _p("Sona Masoori Rice"),
    _p("Parle-G Biscuit"),
    _p("Fortune Sunflower Oil"),
    _p("Tata Salt"),
]


def test_unique_name_is_a_direct_match() -> None:
    result = match_product("tata salt", CATALOGUE)
    assert result.kind == "direct"
    assert result.candidates[0].name == "Tata Salt"


def test_generic_word_is_ambiguous_and_lists_all_rice() -> None:
    result = match_product("rice", CATALOGUE)
    assert result.kind == "ambiguous"
    assert {c.name for c in result.candidates} == {"Basmati Rice", "Sona Masoori Rice"}


def test_typo_still_matches() -> None:
    result = match_product("parleg biscut", CATALOGUE)
    assert result.kind == "direct"
    assert result.candidates[0].name == "Parle-G Biscuit"


def test_unknown_item_is_none() -> None:
    result = match_product("laptop", CATALOGUE)
    assert result.kind == "none"
    assert result.candidates == ()


def test_candidates_are_capped() -> None:
    many = [_p(f"Rice {i}") for i in range(20)]
    result = match_product("rice", many)
    assert result.kind == "ambiguous"
    assert len(result.candidates) == MAX_CANDIDATES


def test_out_of_stock_is_reported_not_hidden() -> None:
    result = match_product("tata salt", [_p("Tata Salt", in_stock=False)])
    assert result.kind == "direct"
    assert not result.candidates[0].in_stock


def test_suggest_offers_near_spellings() -> None:
    from maneeo_bot.agent.matcher import suggest

    assert [p.name for p in suggest("basmatee chawal", CATALOGUE)] == ["Basmati Rice"]


def test_suggest_offers_nothing_for_unrelated_words() -> None:
    from maneeo_bot.agent.matcher import suggest

    assert suggest("laptop", CATALOGUE) == ()
    assert suggest("surf excel", CATALOGUE) == ()


def test_suggest_skips_out_of_stock() -> None:
    from maneeo_bot.agent.matcher import suggest

    assert suggest("tata", [_p("Tata Salt", in_stock=False)]) == ()


def test_filler_words_do_not_hurt_matching() -> None:
    assert match_product("basmati wala", CATALOGUE).candidates[0].name == "Basmati Rice"
