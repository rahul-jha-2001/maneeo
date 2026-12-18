import argparse
import asyncio
import sys

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from src.audit.service import record_audit
from src.identity.models import User
from src.identity.phone import normalize_in_phone
from src.premises.models import Membership, Premises
from src.shared.database import async_session_factory
from src.shared.errors import AppException
from src.shared.models import utc_now


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="python -m src.admin.cli")
    sub = parser.add_subparsers(dest="command", required=True)

    p_suspend = sub.add_parser("suspend", help="Suspend a pharmacy public page")
    p_suspend.add_argument("--slug", required=True)
    p_suspend.add_argument("--reason", required=True)
    p_suspend.add_argument("--admin", required=True)

    p_unsuspend = sub.add_parser("unsuspend", help="Lift suspension on a pharmacy public page")
    p_unsuspend.add_argument("--slug", required=True)
    p_unsuspend.add_argument("--admin", required=True)

    p_find = sub.add_parser("find", help="Find premises by slug or owner phone")
    group = p_find.add_mutually_exclusive_group(required=True)
    group.add_argument("--slug")
    group.add_argument("--phone")
    return parser


def _premises_status(p: Premises) -> str:
    if p.closed_at is not None:
        return "closed"
    if p.suspended_at is not None:
        return "suspended"
    if p.current_publication_id is not None:
        return "published"
    return "unpublished"


async def run_cli(
    argv: list[str],
    *,
    session_factory: async_sessionmaker[AsyncSession] = async_session_factory,
) -> tuple[int, str]:
    parser = _build_parser()
    args = parser.parse_args(argv)

    async with session_factory() as db:
        if args.command == "suspend":
            premises = (
                await db.execute(select(Premises).where(Premises.slug == args.slug))
            ).scalar_one_or_none()
            if premises is None:
                return 1, f"Premises with slug {args.slug!r} not found"

            now = utc_now()
            premises.suspended_at = now
            premises.suspended_reason = args.reason
            record_audit(
                db,
                premises_id=premises.id,
                actor=f"admin:{args.admin}",
                action="premises.suspended",
                entity_type="premises",
                entity_id=premises.id,
                after={"suspended_at": now.isoformat(), "suspended_reason": args.reason},
            )
            await db.commit()
            return 0, f"Suspended {premises.slug} ({premises.id})"

        if args.command == "unsuspend":
            premises = (
                await db.execute(select(Premises).where(Premises.slug == args.slug))
            ).scalar_one_or_none()
            if premises is None:
                return 1, f"Premises with slug {args.slug!r} not found"

            before = {
                "suspended_at": (
                    premises.suspended_at.isoformat() if premises.suspended_at else None
                ),
                "suspended_reason": premises.suspended_reason,
            }
            premises.suspended_at = None
            premises.suspended_reason = None
            record_audit(
                db,
                premises_id=premises.id,
                actor=f"admin:{args.admin}",
                action="premises.unsuspended",
                entity_type="premises",
                entity_id=premises.id,
                before=before,
                after={"suspended_at": None, "suspended_reason": None},
            )
            await db.commit()
            return 0, f"Unsuspended {premises.slug} ({premises.id})"

        if args.command == "find":
            if args.slug:
                stmt = (
                    select(Premises, User.phone_number)
                    .outerjoin(
                        Membership,
                        (Membership.premises_id == Premises.id)
                        & (Membership.role == "owner")
                        & (Membership.status == "active"),
                    )
                    .outerjoin(User, User.id == Membership.user_id)
                    .where(Premises.slug == args.slug)
                )
            else:
                try:
                    phone = normalize_in_phone(args.phone)
                except AppException as err:
                    return 1, err.message
                stmt = (
                    select(Premises, User.phone_number)
                    .join(Membership, Membership.premises_id == Premises.id)
                    .join(User, User.id == Membership.user_id)
                    .where(User.phone_number == phone, Membership.status == "active")
                    .order_by(Premises.created_at.asc())
                )

            rows = (await db.execute(stmt)).all()
            if not rows:
                return 1, "No matching premises found"

            lines: list[str] = []
            for p, owner_phone in rows:
                lines.append(
                    f"id={p.id} slug={p.slug} name={p.name} "
                    f"owner_phone={owner_phone or 'unknown'} status={_premises_status(p)}"
                )
            return 0, "\n".join(lines)

    return 1, "Unknown command"


def main(argv: list[str] | None = None) -> int:
    code, output = asyncio.run(run_cli(argv if argv is not None else sys.argv[1:]))
    print(output)
    return code


if __name__ == "__main__":
    raise SystemExit(main())
