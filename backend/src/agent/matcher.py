import re
from dataclasses import dataclass
from difflib import SequenceMatcher
from typing import Literal

from src.agent.catalog_view import ProductView

# WhatsApp list messages allow 10 rows; one is kept for "None of these".
MAX_CANDIDATES = 9
_MIN_SCORE = 0.55
_DIRECT_SCORE = 0.85
_DIRECT_MARGIN = 0.1

_NON_WORD = re.compile(r"[^a-z0-9 ]+")


@dataclass(frozen=True)
class MatchResult:
    kind: Literal["direct", "ambiguous", "none"]
    candidates: tuple[ProductView, ...]


def _norm(text: str) -> str:
    return _NON_WORD.sub("", text.lower().replace("-", ""))


def _token_score(query_token: str, name_tokens: list[str]) -> float:
    return max((SequenceMatcher(None, query_token, t).ratio() for t in name_tokens), default=0.0)


def _score(query: str, name: str) -> float:
    q_tokens, n_tokens = _norm(query).split(), _norm(name).split()
    if not q_tokens or not n_tokens:
        return 0.0
    # Every query word must find a close name word; short queries ("rice") match any
    # product containing them, and extra name words are not penalised.
    per_token = [_token_score(t, n_tokens) for t in q_tokens]
    coverage = sum(per_token) / len(per_token)
    whole = SequenceMatcher(None, _norm(query), _norm(name)).ratio()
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
