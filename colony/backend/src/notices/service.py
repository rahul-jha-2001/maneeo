"""Official announcements: who may post, who sees them, and who has read them."""

from collections import defaultdict
from collections.abc import Collection, Sequence
from uuid import UUID

from sqlalchemy import ColumnElement, and_, exists, or_, select, union
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from src.files import service as files
from src.gate.common import flat_labels, user_names
from src.identity.models import User
from src.notices.models import Notice, NoticeBlock, NoticeFile, NoticeRead
from src.notices.schemas import NoticeIn, NoticeOut, NoticeReaders, NotRead
from src.notifications.service import Message, Text, notify
from src.properties.access import Access
from src.properties.common import audit
from src.properties.models import HOME, Block, Flat, FlatUser, SocietyRole
from src.shared.errors import Conflict, Forbidden, NotFound, Unprocessable
from src.shared.models import utc_now
from src.shared.paging import Cursor
from src.shared.schemas import Page, PhotoLink


def _may_manage(access: Access, block_ids: Collection[UUID]) -> bool:
    """The office, or a secretary when the notice is only for blocks they look after."""
    return access.can("notices") or (
        bool(block_ids) and set(block_ids) <= access.blocks_for("notices")
    )


async def _visible(db: AsyncSession, access: Access) -> ColumnElement[bool]:
    in_society = Notice.society_id == access.society.id
    if access.can("notices"):
        return in_society
    mine = access.blocks_for("notices")
    homes = set(await db.scalars(select(Flat.block_id).where(Flat.id.in_(access.flat_ids))))
    addressed = NoticeBlock.notice_id == Notice.id
    current = and_(
        Notice.withdrawn_at.is_(None),
        or_(Notice.expires_at.is_(None), Notice.expires_at > utc_now()),
        or_(
            ~exists().where(addressed),
            exists().where(addressed, NoticeBlock.block_id.in_(mine | (homes - {None}))),
        ),
    )
    # A secretary keeps seeing old notices that were only for their own blocks.
    own = and_(
        exists().where(addressed, NoticeBlock.block_id.in_(mine)),
        ~exists().where(addressed, NoticeBlock.block_id.not_in(mine)),
    )
    return and_(in_society, or_(current, own) if mine else current)


async def _find(db: AsyncSession, access: Access, notice_id: UUID) -> Notice:
    notice = await db.scalar(
        select(Notice).where(Notice.id == notice_id, await _visible(db, access))
    )
    if notice is None:
        raise NotFound("notice_not_found", "Notice not found")
    return notice


async def _find_managed(db: AsyncSession, access: Access, notice_id: UUID) -> Notice:
    notice = await _find(db, access, notice_id)
    blocks = await db.scalars(
        select(NoticeBlock.block_id).where(NoticeBlock.notice_id == notice.id)
    )
    if not _may_manage(access, blocks.all()):
        raise Forbidden("not_allowed", "Only the office can do this")
    return notice


async def _outs(db: AsyncSession, access: Access, notices: Sequence[Notice]) -> list[NoticeOut]:
    ids = [n.id for n in notices]
    blocks: defaultdict[UUID, list[tuple[UUID, str]]] = defaultdict(list)
    for notice_id, block_id, name in await db.execute(
        select(NoticeBlock.notice_id, Block.id, Block.name)
        .join(Block, Block.id == NoticeBlock.block_id)
        .where(NoticeBlock.notice_id.in_(ids))
        .order_by(Block.sort_order, Block.name)
    ):
        blocks[notice_id].append((block_id, name))
    photos: defaultdict[UUID, list[UUID]] = defaultdict(list)
    for notice_id, file_id in await db.execute(
        select(NoticeFile.notice_id, NoticeFile.file_id).where(NoticeFile.notice_id.in_(ids))
    ):
        photos[notice_id].append(file_id)
    links = await files.file_links(
        db, society_id=access.society.id, file_ids=[i for some in photos.values() for i in some]
    )
    read = set(
        await db.scalars(
            select(NoticeRead.notice_id).where(
                NoticeRead.user_id == access.user.id, NoticeRead.notice_id.in_(ids)
            )
        )
    )
    names = await user_names(db, {n.created_by_user_id for n in notices})
    return [
        NoticeOut(
            id=n.id,
            title=n.title,
            body=n.body,
            is_urgent=n.is_urgent,
            posted_by=names.get(n.created_by_user_id, ""),
            blocks=[name for _, name in blocks[n.id]],
            published_at=n.published_at,
            expires_at=n.expires_at,
            withdrawn_at=n.withdrawn_at,
            is_read=n.id in read,
            can_manage=_may_manage(access, [block_id for block_id, _ in blocks[n.id]]),
            photos=[PhotoLink(id=i, url=links[i]) for i in photos[n.id] if i in links],
        )
        for n in notices
    ]


async def list_page(
    db: AsyncSession, access: Access, *, unread: bool, before: Cursor | None, limit: int
) -> Page[NoticeOut]:
    query = select(Notice).where(await _visible(db, access))
    if unread:
        query = query.where(
            Notice.withdrawn_at.is_(None),
            or_(Notice.expires_at.is_(None), Notice.expires_at > utc_now()),
            ~exists().where(
                NoticeRead.notice_id == Notice.id, NoticeRead.user_id == access.user.id
            ),
        )
    if before is not None:
        query = query.where(before.older(Notice.published_at, Notice.id))
    query = query.order_by(Notice.published_at.desc(), Notice.id.desc())
    rows = (await db.scalars(query.limit(limit + 1))).all()
    page = rows[:limit]
    return Page(
        items=await _outs(db, access, page),
        next_before=str(Cursor(page[-1].published_at, page[-1].id)) if len(rows) > limit else None,
    )


async def get_one(db: AsyncSession, access: Access, notice_id: UUID) -> NoticeOut:
    return (await _outs(db, access, [await _find(db, access, notice_id)]))[0]


async def _saved_before(db: AsyncSession, access: Access, notice_id: UUID) -> bool:
    saved = await db.get(Notice, notice_id)
    if saved is None:
        return False
    if saved.society_id != access.society.id or saved.created_by_user_id != access.user.id:
        raise Conflict("id_taken", "This id is already used")
    return True


async def create(db: AsyncSession, access: Access, body: NoticeIn) -> NoticeOut:
    society_id = access.society.id
    block_ids = set(body.block_ids)
    if not _may_manage(access, block_ids):
        raise Forbidden("not_allowed", "You can only post to the blocks you look after")
    if await _saved_before(db, access, body.id):
        return await get_one(db, access, body.id)
    if body.expires_at is not None and body.expires_at <= utc_now():
        raise Unprocessable("already_expired", "The end time has already passed")
    known = await db.scalars(
        select(Block.id).where(Block.society_id == society_id, Block.id.in_(block_ids))
    )
    if block_ids - set(known):
        raise NotFound("block_not_found", "Block not found")
    photo_ids = list(dict.fromkeys(body.photo_ids))
    await files.require_files(
        db, society_id=society_id, file_ids=photo_ids, purpose="notice", user_id=access.user.id
    )
    notice = Notice(
        id=body.id,
        society_id=society_id,
        title=body.title,
        body=body.body,
        is_urgent=body.is_urgent,
        created_by_user_id=access.user.id,
        expires_at=body.expires_at,
    )
    try:
        async with db.begin_nested():
            db.add(notice)
            await db.flush()
    except IntegrityError:
        # The same notice arrived again while the first one was being saved.
        if await _saved_before(db, access, body.id):
            return await get_one(db, access, body.id)
        raise
    db.add_all(
        NoticeBlock(society_id=society_id, notice_id=notice.id, block_id=block_id)
        for block_id in block_ids
    )
    db.add_all(
        NoticeFile(society_id=society_id, notice_id=notice.id, file_id=file_id)
        for file_id in photo_ids
    )
    db.add(NoticeRead(notice_id=notice.id, user_id=access.user.id))
    audit(db, access, "notice.posted", "notice", notice.id, urgent=body.is_urgent)
    # The inbox keeps the title only, so a withdrawn notice cannot be read there.
    await notify(
        db,
        society_id=society_id,
        user_ids=await _audience(db, society_id, block_ids) - {access.user.id},
        kind="notice",
        message=Message(
            en=Text("Urgent notice" if body.is_urgent else "New notice", body.title),
            hi=Text("ज़रूरी सूचना" if body.is_urgent else "नई सूचना", body.title),
        ),
        link={"screen": "notice", "society_id": str(society_id), "id": str(notice.id)},
        loud=body.is_urgent,
    )
    await db.commit()
    return await get_one(db, access, notice.id)


async def _audience(db: AsyncSession, society_id: UUID, block_ids: Collection[UUID]) -> set[UUID]:
    staff = select(SocietyRole.user_id).where(
        SocietyRole.society_id == society_id, SocietyRole.status == "active"
    )
    people = select(FlatUser.user_id).where(
        FlatUser.society_id == society_id,
        FlatUser.status == "active",
        FlatUser.relation.in_(HOME),
    )
    if block_ids:
        staff = staff.where(SocietyRole.block_id.in_(block_ids))
        people = people.join(Flat, Flat.id == FlatUser.flat_id).where(Flat.block_id.in_(block_ids))
    return set(await db.scalars(union(staff, people)))


async def mark_read(db: AsyncSession, access: Access, notice_id: UUID) -> None:
    notice = await _find(db, access, notice_id)
    await db.execute(
        insert(NoticeRead)
        .values(notice_id=notice.id, user_id=access.user.id, read_at=utc_now())
        .on_conflict_do_nothing()
    )
    await db.commit()


async def withdraw(db: AsyncSession, access: Access, notice_id: UUID) -> NoticeOut:
    notice = await _find_managed(db, access, notice_id)
    if notice.withdrawn_at is None:
        notice.withdrawn_at = utc_now()
        audit(db, access, "notice.withdrawn", "notice", notice.id)
        await db.commit()
    return await get_one(db, access, notice_id)


async def readers(db: AsyncSession, access: Access, notice_id: UUID) -> NoticeReaders:
    notice = await _find_managed(db, access, notice_id)
    has_read = exists().where(
        NoticeRead.notice_id == notice.id, NoticeRead.user_id == FlatUser.user_id
    )
    query = (
        select(
            User.id,
            User.display_name,
            User.has_joined,
            FlatUser.flat_id,
            has_read.label("has_read"),
        )
        .join(User, User.id == FlatUser.user_id)
        .where(
            FlatUser.society_id == access.society.id,
            FlatUser.status == "active",
            FlatUser.relation.in_(HOME),
        )
    )
    block_ids = (
        await db.scalars(select(NoticeBlock.block_id).where(NoticeBlock.notice_id == notice.id))
    ).all()
    if block_ids:
        query = query.join(Flat, Flat.id == FlatUser.flat_id).where(Flat.block_id.in_(block_ids))
    rows = (await db.execute(query)).all()
    labels = await flat_labels(db, access.society.id, {row.flat_id for row in rows})
    order = {flat_id: place for place, flat_id in enumerate(labels)}
    missing = sorted(
        (row for row in rows if not row.has_read), key=lambda r: (order[r.flat_id], r.display_name)
    )
    return NoticeReaders(
        total=len(rows),
        read=len(rows) - len(missing),
        not_read=[
            NotRead(
                user_id=r.id,
                name=r.display_name,
                flat=labels[r.flat_id],
                has_joined=r.has_joined,
            )
            for r in missing
        ],
    )
