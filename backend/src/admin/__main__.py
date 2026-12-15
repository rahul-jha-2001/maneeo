"""Operator commands.

    python -m src.admin seed-demo <firebase uid>
    python -m src.admin whatsapp-import <store id> <waba id> <phone number id>

On the VM: docker compose exec api python -m src.admin seed-demo <firebase uid>
"""

import argparse
import asyncio
import getpass
import sys
import uuid

import src.main  # noqa: F401  registers every model, as the server does at startup
from src.admin.commands import (
    AdminCommandError,
    seed_demo_store,
    whatsapp_import,
    whatsapp_list,
    whatsapp_retire,
)
from src.shared.config import get_settings
from src.shared.database import async_session_factory


async def _seed_demo(firebase_uid: str) -> None:
    async with async_session_factory() as db:
        result = await seed_demo_store(db, firebase_uid, get_settings())
    print(result.model_dump_json(indent=2))


async def _whatsapp(args: argparse.Namespace) -> None:
    async with async_session_factory() as db:
        if args.command == "whatsapp-list":
            print("connection_id\tstore_id\tnumber\tstatus\tstep")
            for row in await whatsapp_list(db):
                print(row)
        elif args.command == "whatsapp-import":
            cid = await whatsapp_import(
                db, args.store_id, args.waba_id, args.phone_number_id, _read_token()
            )
            print(f"Connected. Connection ID: {cid}")
        else:
            await whatsapp_retire(db, args.connection_id, args.reason)


def _read_token() -> str:
    """Read the access token without putting it in shell history or the process list."""
    if sys.stdin.isatty():
        return getpass.getpass("WhatsApp access token: ")
    return sys.stdin.readline()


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
    commands.add_parser("whatsapp-list", help="List WhatsApp connections and provisioning steps")
    imp = commands.add_parser(
        "whatsapp-import",
        help="Link a Cloud API number from your own WhatsApp account to a store, for testing. "
        "Reads the access token from a hidden prompt or standard input.",
    )
    imp.add_argument("store_id", type=uuid.UUID)
    imp.add_argument("waba_id", help="WhatsApp Business Account ID")
    imp.add_argument("phone_number_id", help="Phone number ID from WhatsApp > API Setup")
    retire = commands.add_parser("whatsapp-retire", help="Retire a WhatsApp connection")
    retire.add_argument("connection_id", type=uuid.UUID)
    retire.add_argument("--reason", required=True)
    args = parser.parse_args(argv)

    try:
        if args.command == "seed-demo":
            asyncio.run(_seed_demo(args.firebase_uid))
        else:
            asyncio.run(_whatsapp(args))
    except AdminCommandError as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
