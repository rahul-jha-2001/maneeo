import secrets

JOIN_CODE_ALPHABET: str = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
JOIN_CODE_LENGTH: int = 6


def generate_join_code() -> str:
    """Generate a cryptographically secure 6-character uppercase alphanumeric join code."""
    return "".join(secrets.choice(JOIN_CODE_ALPHABET) for _ in range(JOIN_CODE_LENGTH))


def normalize_join_code(code: str) -> str:
    """Normalize a join code by trimming and converting to uppercase."""
    return code.strip().upper()


def is_valid_join_code(code: str) -> bool:
    """Validate that normalized join code is 6 chars and drawn from approved alphabet."""
    normalized = normalize_join_code(code)
    if len(normalized) != JOIN_CODE_LENGTH:
        return False
    return all(char in JOIN_CODE_ALPHABET for char in normalized)
