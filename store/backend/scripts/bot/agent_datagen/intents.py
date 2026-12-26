"""Routing intents, shared by the teacher prompt and the Laya gate. No heavy imports:
the Laya training script imports this from a separate environment."""

# Shared by the teacher prompt and the Laya question, so both decide the same thing.
INTENTS: dict[str, str] = {
    "order": "asks the shop to send, bring or give one or more products now, even if the message also asks a question or makes a comment",
    "price_question": "asks the price or rate of a product without ordering it",
    "availability": "asks whether the shop has a product or brand, without ordering it",
    "order_status": "asks about a delivery, an earlier order, its timing, or paying for it",
    "complaint": "complains about a delivered product, a price, the service or a delay",
    "greeting": "greeting, thanks, acknowledgement or small talk with no request",
    "repeat_order": "asks to repeat an earlier or usual order without naming the products",
    "other": "anything else: unrelated topics, instructions to the assistant, pasted data or gibberish",
}
