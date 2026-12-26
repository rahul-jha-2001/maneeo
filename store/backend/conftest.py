"""Root conftest: runs before tests/conftest.py imports the application."""

import os

# Test runs must never export traces or record request bodies.
os.environ.setdefault("ENVIRONMENT", "test")
