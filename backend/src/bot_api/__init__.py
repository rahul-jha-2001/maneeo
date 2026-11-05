"""Bot API release 2: store bot keys and the notification outbox."""

from src.bot_api.models import BotKey, BotOutboxEvent

__all__ = ["BotKey", "BotOutboxEvent"]
