"""Operator commands.

``python -m src.admin.cli create-society --name N --admin-name A --admin-phone P``
"""

import argparse
import asyncio
import sys

import src.model_registry  # noqa: F401
from src.properties.societies import create_society
from src.shared.database import async_session_factory, engine
from src.shared.errors import AppException


def _name(value: str) -> str:
    name = value.strip()
    if not 1 <= len(name) <= 120:
        raise argparse.ArgumentTypeError("name must be 1 to 120 characters")
    return name


async def _run(args: argparse.Namespace) -> None:
    try:
        async with async_session_factory() as db:
            society_id = await create_society(
                db, name=args.name, admin_name=args.admin_name, admin_phone=args.admin_phone
            )
            await db.commit()
        print(society_id)
    finally:
        await engine.dispose()


def main() -> None:
    parser = argparse.ArgumentParser(prog="python -m src.admin.cli")
    commands = parser.add_subparsers(dest="command", required=True)
    create = commands.add_parser("create-society", help="add a society and its first main admin")
    create.add_argument("--name", required=True, type=_name)
    create.add_argument("--admin-name", required=True, type=_name)
    create.add_argument("--admin-phone", required=True)
    args = parser.parse_args()
    try:
        asyncio.run(_run(args))
    except AppException as error:
        sys.exit(error.message)


if __name__ == "__main__":
    main()
