import re
from dataclasses import dataclass
from difflib import SequenceMatcher
from typing import Literal

from maneeo_bot.agent.catalog_view import ProductView

# WhatsApp list messages allow 10 rows; one is kept for "None of these".
MAX_CANDIDATES = 9
_MIN_SCORE = 0.55
_DIRECT_SCORE = 0.85
_DIRECT_MARGIN = 0.1

# A suggestion needs one typed word that is a near spelling of a word in the name.
# Whole-name scores are too noisy for this: "laptop" scores 0.5 against "Potato".
_SUGGEST_WORD_SCORE = 0.75
MAX_SUGGESTIONS = 3

_NON_WORD = re.compile(r"[^a-z0-9 ]+")
# Words customers add around a product name that never name a product themselves.
_FILLER = {"wala", "wali", "wale", "vala", "chahiye", "please", "plz", "bhaiya", "bhai", "ji"}


@dataclass(frozen=True)
class MatchResult:
    kind: Literal["direct", "ambiguous", "none"]
    candidates: tuple[ProductView, ...]


def _norm(text: str) -> str:
    return _NON_WORD.sub("", text.lower().replace("-", ""))


def _token_score(query_token: str, name_tokens: list[str]) -> float:
    return max((SequenceMatcher(None, query_token, t).ratio() for t in name_tokens), default=0.0)


def _score(query: str, name: str) -> float:
    q_tokens = [t for t in _norm(query).split() if t not in _FILLER]
    n_tokens = _norm(name).split()
    if not q_tokens or not n_tokens:
        return 0.0
    # Every query word must find a close name word; short queries ("rice") match any
    # product containing them, and extra name words are not penalised.
    per_token = [_token_score(t, n_tokens) for t in q_tokens]
    coverage = sum(per_token) / len(per_token)
    whole = SequenceMatcher(None, " ".join(q_tokens), _norm(name)).ratio()
    return max(coverage * 0.8 + whole * 0.2, whole)


def match_product(query: str, catalogue: list[ProductView]) -> MatchResult:
    scored = sorted(
        ((_score(query, p.name), p) for p in catalogue), key=lambda sp: sp[0], reverse=True
    )
    hits = [(s, p) for s, p in scored if s >= _MIN_SCORE]
    if not hits:
        return MatchResult("none", ())
    top_score = hits[0][0]
    runner_up = hits[1][0] if len(hits) > 1 else 0.0
    if top_score >= _DIRECT_SCORE and top_score - runner_up >= _DIRECT_MARGIN:
        return MatchResult("direct", (hits[0][1],))
    return MatchResult("ambiguous", tuple(p for _, p in hits[:MAX_CANDIDATES]))


def suggest(query: str, catalogue: list[ProductView]) -> tuple[ProductView, ...]:
    """Close in-stock products for a query that matched nothing, for "Did you mean…?"."""
    q_tokens = [t for t in _norm(query).split() if t not in _FILLER]

    def shares_a_word(product: ProductView) -> bool:
        n_tokens = _norm(product.name).split()
        return any(_token_score(t, n_tokens) >= _SUGGEST_WORD_SCORE for t in q_tokens)

    scored = sorted(
        ((_score(query, p.name), p) for p in catalogue if p.in_stock and shares_a_word(p)),
        key=lambda sp: sp[0],
        reverse=True,
    )
    return tuple(p for _, p in scored[:MAX_SUGGESTIONS])


def search(query: str, catalogue: list[ProductView]) -> tuple[ProductView, ...]:
    """Every product with a name word close to a word the customer asked about, best first.

    For questions ("biscuit me kya kya hai"): unlike match_product it never picks one, and
    unlike suggest it keeps all matches, in stock or not; the caller decides what to show.
    """
    q_tokens = [t for t in _norm(query).split() if t not in _FILLER]

    def shares_a_word(product: ProductView) -> bool:
        n_tokens = _norm(product.name).split()
        return any(_token_score(t, n_tokens) >= _SUGGEST_WORD_SCORE for t in q_tokens)

    scored = sorted(
        ((_score(query, p.name), p) for p in catalogue if shares_a_word(p)),
        key=lambda sp: sp[0],
        reverse=True,
    )
    return tuple(p for _, p in scored)
