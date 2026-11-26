"""Operator commands.

    python -m src.admin seed-demo <firebase uid>

On the VM: docker compose exec api python -m src.admin seed-demo <firebase uid>
"""

import argparse
import asyncio
import sys

import src.main  # noqa: F401  registers every model, as the server does at startup
from src.admin.commands import AdminCommandError, seed_demo_store
from src.shared.config import get_settings
from src.shared.database import async_session_factory


async def _seed_demo(firebase_uid: str) -> None:
    async with async_session_factory() as db:
        result = await seed_demo_store(db, firebase_uid, get_settings())
    print(result.model_dump_json(indent=2))


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="python -m src.admin",
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    commands = parser.add_subparsers(dest="command", required=True)
    seed = commands.add_parser(
        "seed-demo",
        help="Create or top up the Maneeo Demo Shop for a user who has signed in once.",
    )
    seed.add_argument("firebase_uid", help="Firebase Console > Authentication > Users > User UID")
    args = parser.parse_args(argv)

    try:
        if args.command == "seed-demo":
            asyncio.run(_seed_demo(args.firebase_uid))
    except AdminCommandError as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
