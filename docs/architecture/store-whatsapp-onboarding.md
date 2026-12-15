# Store-owned WhatsApp connections

Each Maneeo store connects its own WhatsApp Business app number to Maneeo through Meta's Embedded Signup Coexistence flow. The owner keeps using the Business app, and Maneeo's bot answers on the same number through the Cloud API. When the owner replies from the app, the bot pauses in that chat.

- **Routing:** PostgreSQL (`store_whatsapp_connections`) maps Meta's phone-number ID to a store. Lookups happen per message, so a new store works without a restart.
- **Sender pinning:** conversations, messages, orders and outbox events record which connection they belong to. Work for a connection that is no longer active fails; it is never sent through another number.
- **Signup:** a first-party browser page, bound to the owner's signup session, runs Meta's flow. The backend verifies the assets with Meta, stores the token encrypted, subscribes the app to the WABA, and makes Meta's one-time contacts and history sync calls within 24 hours.
- **Lifecycle:** the owner can disconnect from Maneeo or from the Business app (an `account_update` webhook). Lost access shows up in store settings with a next action.

The full contracts are in the [specification](../superpowers/specs/2026-12-15-store-whatsapp-onboarding-design.md); the task order is in the [implementation plan](../superpowers/plans/2026-12-15-store-whatsapp-onboarding.md).
