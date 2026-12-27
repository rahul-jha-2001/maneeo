"""Operator commands. ``python -m src.admin.cli create-organization --name N --owner-phone P``"""

import argparse
import asyncio
import sys
from uuid import UUID

import src.model_registry  # noqa: F401
from src.properties.models import Organization
from src.properties.organizations import invite_member
from src.shared.audit import record_audit
from src.shared.database import async_session_factory, engine
from src.shared.errors import AppException


async def create_organization(name: str, owner_phone: str) -> UUID:
    async with async_session_factory() as db:
        organization = Organization(name=name)
        db.add(organization)
        await db.flush()
        owner = await invite_member(db, organization.id, owner_phone, "owner")
        record_audit(
            db,
            action="organization.created",
            entity_type="organization",
            entity_id=organization.id,
            actor_user_id=None,
            organization_id=organization.id,
            details={"fields": ["name"], "owner_member_id": str(owner.id)},
        )
        await db.commit()
        return organization.id


def _name(value: str) -> str:
    name = value.strip()
    if not 1 <= len(name) <= 120:
        raise argparse.ArgumentTypeError("name must be 1 to 120 characters")
    return name


async def _run(args: argparse.Namespace) -> None:
    try:
        print(await create_organization(args.name, args.owner_phone))
    finally:
        await engine.dispose()


def main() -> None:
    parser = argparse.ArgumentParser(prog="python -m src.admin.cli")
    commands = parser.add_subparsers(dest="command", required=True)
    create = commands.add_parser("create-organization", help="add a builder and invite its owner")
    create.add_argument("--name", required=True, type=_name)
    create.add_argument("--owner-phone", required=True)
    args = parser.parse_args()
    try:
        asyncio.run(_run(args))
    except AppException as error:
        sys.exit(error.message)


if __name__ == "__main__":
    main()
