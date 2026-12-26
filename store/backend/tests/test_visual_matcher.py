import uuid
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from typing import ClassVar, cast

import pytest
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select, text
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from src.main import app
from src.shared.database import async_session_factory, engine
from src.sync.models import StoreSyncState
from src.visual.embedder import pack_vector, unpack_vector
from src.visual.matcher import index_image, index_product, is_barcodeless, match
from tests.conftest import bootstrap_test_store
from tests.visual_helpers import FakeEmbedder, create_product, jpeg, upload_photo

RED = (230, 30, 30)
BLUE = (30, 30, 230)
GREEN = (30, 230, 30)


@asynccontextmanager
async def _store_ctx(
    uid: str = "owner-a", phone: str = "+919100000001"
) -> AsyncIterator[tuple[AsyncClient, uuid.UUID, dict[str, str]]]:
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        _, store_id, headers = await bootstrap_test_store(client, uid=uid, phone=phone)
        yield client, uuid.UUID(store_id), headers


async def _first_image_id(product_id: str) -> uuid.UUID:
    async with async_session_factory() as s:
        row = await s.execute(
            text("SELECT id FROM product_images WHERE product_id = :p ORDER BY position LIMIT 1"),
            {"p": product_id},
        )
        image_id = row.scalar_one()
        assert isinstance(image_id, uuid.UUID)
        return image_id


async def _embedding_state(image_id: uuid.UUID) -> tuple[bytes | None, str | None]:
    async with async_session_factory() as s:
        row = await s.execute(
            text("SELECT embedding, embedding_model FROM product_images WHERE id = :i"),
            {"i": image_id},
        )
        emb, model = row.one()
        return (bytes(emb) if emb is not None else None, model)


async def _seed_sync_state(store_id: uuid.UUID) -> None:
    async with async_session_factory() as s:
        s.add(StoreSyncState(store_id=store_id))
        await s.commit()


async def _embedding_revision(store_id: uuid.UUID) -> int:
    async with async_session_factory() as s:
        revision = await s.scalar(
            select(StoreSyncState.embedding_revision).where(StoreSyncState.store_id == store_id)
        )
    assert revision is not None
    return revision


class _CommitTracingSession(AsyncSession):
    """Records the embedding revision visible inside each committing transaction.

    Reading the value through the session's own connection at commit time proves
    the revision increment was flushed in the same transaction as the vector
    write, before that transaction committed.
    """

    commits: ClassVar[list[int]] = []

    async def commit(self) -> None:
        revision = await self.scalar(select(StoreSyncState.embedding_revision).limit(1))
        if revision is not None:
            type(self).commits.append(int(revision))
        await super().commit()


def _tracing_factory() -> async_sessionmaker[AsyncSession]:
    _CommitTracingSession.commits = []
    return cast(
        async_sessionmaker[AsyncSession],
        async_sessionmaker(
            bind=engine,
            class_=_CommitTracingSession,
            expire_on_commit=False,
            autoflush=False,
        ),
    )


@pytest.mark.asyncio
async def test_is_barcodeless_rules() -> None:
    async with _store_ctx() as (client, store_id, headers):
        plain, _ = await create_product(client, headers, "Loose Onion")
        coded, _ = await create_product(client, headers, "Biscuit", barcode="8901234567890")
        async with async_session_factory() as s:
            assert await is_barcodeless(s, store_id, uuid.UUID(plain)) is True
            assert await is_barcodeless(s, store_id, uuid.UUID(coded)) is False


@pytest.mark.asyncio
async def test_index_image_embeds_only_barcodeless_products() -> None:
    embedder = FakeEmbedder()
    async with _store_ctx() as (client, _, headers):
        plain, _ = await create_product(client, headers, "Loose Onion")
        coded, _ = await create_product(client, headers, "Biscuit", barcode="8901234567890")
        await upload_photo(client, headers, plain, jpeg(RED))
        await upload_photo(client, headers, coded, jpeg(BLUE))
        plain_img = await _first_image_id(plain)
        coded_img = await _first_image_id(coded)

        assert await index_image(async_session_factory, embedder, plain_img) is True
        assert await index_image(async_session_factory, embedder, coded_img) is False

        emb, model = await _embedding_state(plain_img)
        assert emb is not None and model == embedder.model_id
        assert unpack_vector(emb).shape[0] == embedder.dim
        assert (await _embedding_state(coded_img)) == (None, None)


@pytest.mark.asyncio
async def test_index_image_never_raises_and_leaves_embedding_null() -> None:
    async with _store_ctx() as (client, _, headers):
        plain, _ = await create_product(client, headers)
        await upload_photo(client, headers, plain, jpeg(RED))
        image_id = await _first_image_id(plain)
        assert await index_image(async_session_factory, FakeEmbedder(fail=True), image_id) is False
        assert await _embedding_state(image_id) == (None, None)


@pytest.mark.asyncio
async def test_index_image_marks_embeddings_before_its_own_commit() -> None:
    async with _store_ctx(uid="vis-commit", phone="+919100000010") as (client, store_id, headers):
        await _seed_sync_state(store_id)
        before = await _embedding_revision(store_id)
        pid, _ = await create_product(client, headers)
        await upload_photo(client, headers, pid, jpeg(RED))
        image_id = await _first_image_id(pid)
        embedder = FakeEmbedder()

        assert await index_image(_tracing_factory(), embedder, image_id) is True

        # Exactly one commit happened, and the embedding revision was already
        # incremented inside that same vector-writing transaction.
        assert _CommitTracingSession.commits == [before + 1]
        assert await _embedding_revision(store_id) == before + 1
        emb, model = await _embedding_state(image_id)
        assert emb is not None and model == embedder.model_id


@pytest.mark.asyncio
async def test_index_product_embeds_missing_photos_only() -> None:
    embedder = FakeEmbedder()
    async with _store_ctx() as (client, store_id, headers):
        pid, _ = await create_product(client, headers)
        await upload_photo(client, headers, pid, jpeg(RED))
        await upload_photo(client, headers, pid, jpeg(GREEN))
        assert await index_product(async_session_factory, embedder, store_id, uuid.UUID(pid)) == 2
        assert embedder.calls == 2
        # second run: nothing left to do
        assert await index_product(async_session_factory, embedder, store_id, uuid.UUID(pid)) == 0
        assert embedder.calls == 2


@pytest.mark.asyncio
async def test_match_ranks_by_similarity_best_score_per_product() -> None:
    embedder = FakeEmbedder()
    async with _store_ctx() as (client, store_id, headers):
        red, _ = await create_product(client, headers, "Red Chilli")
        blue, _ = await create_product(client, headers, "Blueberry")
        for pid, colors in ((red, [RED, GREEN]), (blue, [BLUE])):
            for c in colors:
                await upload_photo(client, headers, pid, jpeg(c))
            await index_product(async_session_factory, embedder, store_id, uuid.UUID(pid))

        async with async_session_factory() as s:
            results = await match(s, embedder, store_id, jpeg((220, 40, 40)), k=5, min_score=-1.0)
        assert results[0].product_id == uuid.UUID(red)
        assert len({m.product_id for m in results}) == len(results)  # one row per product
        assert results[0].score > results[-1].score


@pytest.mark.asyncio
async def test_match_excludes_barcoded_inactive_other_store_and_other_model() -> None:
    embedder = FakeEmbedder()
    async with _store_ctx() as (client, store_id, headers):
        ok, _ = await create_product(client, headers, "Loose Onion")
        coded, _ = await create_product(client, headers, "Biscuit", barcode="8901234567890")
        inactive, _ = await create_product(client, headers, "Old Item")
        other_model, _ = await create_product(client, headers, "Stale Embedding")
        for pid in (ok, coded, inactive, other_model):
            await upload_photo(client, headers, pid, jpeg(RED))
        # embed all of them as if they were barcode-less, bypassing the upload rule
        vector = pack_vector(embedder.embed(jpeg(RED)))
        async with async_session_factory() as s:
            for pid, model in (
                (ok, embedder.model_id),
                (coded, embedder.model_id),
                (inactive, embedder.model_id),
                (other_model, "some-old-model"),
            ):
                await s.execute(
                    text(
                        "UPDATE product_images SET embedding = :e, embedding_model = :m "
                        "WHERE product_id = :p"
                    ),
                    {"e": vector, "m": model, "p": pid},
                )
            await s.execute(
                text("UPDATE products SET is_active = false WHERE id = :p"), {"p": inactive}
            )
            await s.commit()

        # a second store with an identical barcode-less product
        _, other_store, other_headers = await bootstrap_test_store(
            client, uid="owner-b", phone="+919100000002", store_name="Other"
        )
        other_pid, _ = await create_product(client, other_headers, "Other Onion")
        await upload_photo(client, other_headers, other_pid, jpeg(RED))
        await index_product(
            async_session_factory, embedder, uuid.UUID(other_store), uuid.UUID(other_pid)
        )

        async with async_session_factory() as s:
            results = await match(s, embedder, store_id, jpeg(RED), k=10, min_score=-1.0)
        assert [m.product_id for m in results] == [uuid.UUID(ok)]


@pytest.mark.asyncio
async def test_pack_level_barcode_makes_product_not_barcodeless() -> None:
    async with _store_ctx() as (client, store_id, headers):
        pid, _ = await create_product(client, headers, "Loose Rice")
        async with async_session_factory() as s:
            option_id = (
                await s.execute(
                    text("SELECT id FROM selling_options WHERE product_id = :p LIMIT 1"),
                    {"p": pid},
                )
            ).scalar_one()
            await s.execute(
                text(
                    "INSERT INTO store_barcode_assignments "
                    "(id, store_id, code, product_id, selling_option_id, is_active, origin, "
                    "created_by_user_id, created_at) "
                    "SELECT gen_random_uuid(), :s, '8909999999999', :p, :o, true, 'manual', "
                    "(SELECT id FROM users LIMIT 1), now()"
                ),
                {"s": store_id, "p": pid, "o": option_id},
            )
            await s.commit()
            assert await is_barcodeless(s, store_id, uuid.UUID(pid)) is False


@pytest.mark.asyncio
async def test_match_empty_min_score_and_no_writes() -> None:
    embedder = FakeEmbedder()
    async with _store_ctx() as (client, store_id, headers):
        async with async_session_factory() as s:
            assert await match(s, embedder, store_id, jpeg(RED), k=5, min_score=0.0) == []
        pid, _ = await create_product(client, headers)
        await upload_photo(client, headers, pid, jpeg(BLUE))
        # photo not embedded yet: not suggested, and matching must not embed it
        async with async_session_factory() as s:
            assert await match(s, embedder, store_id, jpeg(BLUE), k=5, min_score=0.0) == []
        assert (await _embedding_state(await _first_image_id(pid))) == (None, None)

        await index_product(async_session_factory, embedder, store_id, uuid.UUID(pid))
        async with async_session_factory() as s:
            hit = await match(s, embedder, store_id, jpeg(BLUE), k=5, min_score=0.9)
            miss = await match(s, embedder, store_id, jpeg(RED), k=5, min_score=0.9)
        assert [m.product_id for m in hit] == [uuid.UUID(pid)]
        assert miss == []


class _PoolProbeEmbedder(FakeEmbedder):
    """Records how many pooled DB connections are checked out while the model runs."""

    def __init__(self) -> None:
        super().__init__()
        self.checked_out: list[int] = []

    def embed(self, data: bytes) -> list[float]:
        self.checked_out.append(engine.sync_engine.pool.checkedout())  # type: ignore[attr-defined]
        return super().embed(data)


@pytest.mark.asyncio
async def test_index_image_holds_no_db_connection_while_the_model_runs() -> None:
    async with _store_ctx() as (client, _, headers):
        pid, _ = await create_product(client, headers)
        await upload_photo(client, headers, pid, jpeg(RED))
        image_id = await _first_image_id(pid)
        probe = _PoolProbeEmbedder()
        assert await index_image(async_session_factory, probe, image_id) is True
        assert probe.checked_out == [0]


@pytest.mark.asyncio
async def test_match_results_carry_name_and_primary_image_id() -> None:
    async with _store_ctx() as (client, store_id, headers):
        embedder = FakeEmbedder()
        pid, _ = await create_product(client, headers, "Loose Onion")
        await upload_photo(client, headers, pid, jpeg(RED))
        await index_product(async_session_factory, embedder, store_id, uuid.UUID(pid))
        primary = await _first_image_id(pid)
        async with async_session_factory() as s:
            results = await match(s, embedder, store_id, jpeg(RED), k=5, min_score=0.0)
        assert [(m.name, m.primary_image_id) for m in results] == [("Loose Onion", primary)]
