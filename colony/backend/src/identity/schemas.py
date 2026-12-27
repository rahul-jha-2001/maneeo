from typing import Literal
from uuid import UUID

from src.shared.schemas import ApiIn, ApiOut, Name

StaffRole = Literal["admin", "manager", "treasurer", "secretary", "worker", "guard"]
OrgRole = Literal["owner", "viewer"]
Relation = Literal["owner", "tenant", "family"]
Language = Literal["en", "hi"]


class MeUser(ApiOut):
    id: UUID
    name: str  # "" until the person sets it
    phone: str
    language: Language


class MeOrganization(ApiOut):
    id: UUID
    name: str
    role: OrgRole


class MeRole(ApiOut):
    membership_id: UUID
    role: StaffRole
    block_id: UUID | None = None


class MeFlat(ApiOut):
    id: UUID
    occupancy_id: UUID
    label: str  # "B-203"
    relation: Relation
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
    organizations: list[MeOrganization]
    societies: list[MeSociety]


class UpdateMe(ApiIn):
    name: Name | None = None
    language: Language | None = None


class PushDeviceIn(ApiIn):
    platform: Literal["android", "ios"]
    fcm_token: str
