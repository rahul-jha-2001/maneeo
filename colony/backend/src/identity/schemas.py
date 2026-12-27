from typing import Literal
from uuid import UUID

from src.shared.schemas import ApiIn, ApiOut, Name

StaffRole = Literal["admin", "manager", "accountant", "secretary", "worker", "guard"]
HomeRelation = Literal["owner", "tenant", "family"]
HelpRelation = Literal["maid", "cook", "driver", "nanny", "gardener", "helper"]
Relation = HomeRelation | HelpRelation
Language = Literal["en", "hi"]


class MeUser(ApiOut):
    id: UUID
    name: str  # "" until the person sets it
    phone: str
    language: Language


class MeRole(ApiOut):
    role_id: UUID
    role: StaffRole
    block_id: UUID | None = None
    permissions: list[str]  # in that block only, when there is one


class MeFlat(ApiOut):
    id: UUID
    flat_user_id: UUID
    label: str  # "B-203"
    relation: HomeRelation
    lives_here: bool
    approves_visitors: bool
    sees_bills: bool


class MeSociety(ApiOut):
    id: UUID
    name: str
    roles: list[MeRole]
    flats: list[MeFlat]


class Me(ApiOut):
    user: MeUser
    societies: list[MeSociety]


class UpdateMe(ApiIn):
    name: Name | None = None
    language: Language | None = None


class PushDeviceIn(ApiIn):
    platform: Literal["android", "ios"]
    fcm_token: str
