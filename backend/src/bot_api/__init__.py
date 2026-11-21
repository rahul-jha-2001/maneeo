"""Bot API release 2: store bot keys and the notification outbox."""

from src.bot.retail.models import BotOutboxEvent
from src.bot_api.models import BotKey

__all__ = ["BotKey", "BotOutboxEvent"]
