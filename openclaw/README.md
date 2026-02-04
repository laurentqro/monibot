# OpenClaw Integration for Monibot

Use OpenClaw as the conversational AI layer for Monibot, enabling natural language interactions via Telegram, WhatsApp, or any supported platform.

## Architecture

```
User (Telegram/WhatsApp)
        │
        ▼
   ┌─────────┐
   │OpenClaw │ ← monibot-skill.yaml
   └────┬────┘
        │ HTTP API
        ▼
   ┌─────────┐
   │ Monibot │ ← Rails API
   │   API   │
   └────┬────┘
        │
        ▼
   ┌─────────┐
   │Database │
   └─────────┘
```

## Setup

### 1. Deploy Monibot API

Ensure Monibot is running and accessible. The API endpoints are:

```
POST /api/v1/agents/identify    # Register agent (no auth)
GET  /api/v1/buyers             # List buyers
POST /api/v1/buyers             # Create buyer
GET  /api/v1/buyers/:id         # Get buyer
PATCH /api/v1/buyers/:id        # Update buyer
DELETE /api/v1/buyers/:id       # Delete buyer
GET  /api/v1/buyers/:id/matches # Find matches for buyer
GET  /api/v1/listings           # Search listings
GET  /api/v1/listings/:id       # Get listing
GET  /api/v1/listings/stats     # Market statistics
GET  /api/v1/listings/:id/matches # Find buyers for listing
```

### 2. Install the Skill in OpenClaw

```bash
# Copy skill file to OpenClaw skills directory
cp monibot-skill.yaml ~/.openclaw/skills/

# Or link it
ln -s $(pwd)/monibot-skill.yaml ~/.openclaw/skills/
```

### 3. Configure Environment

Add to your OpenClaw environment:

```bash
# .env or openclaw config
MONIBOT_API_URL=https://your-monibot-instance.com
```

### 4. Connect Messaging Platform

Follow OpenClaw docs to connect Telegram, WhatsApp, etc.

## Authentication

The API uses `X-Telegram-ID` header for authentication. OpenClaw automatically passes the user's Telegram ID (or platform equivalent) with each request.

New agents are auto-registered on first API call via `/api/v1/agents/identify`.

## Example Conversations

**Adding a buyer:**
```
User: Add a client named Pierre, looking for a 3-bed apartment
      in Monte-Carlo or Larvotto, max budget 4M, needs parking

Bot: ✓ Created buyer profile for Pierre
     - Sale, Apartment
     - Monte-Carlo, Larvotto
     - 3 rooms
     - Budget: up to 4M €
     - Parking required

     I found 2 matching listings:
     1. Monte-Carlo - 3 rooms - 3.8M € - 120m²
     2. Larvotto - 3 rooms - 4.2M € ⚠️ (200K over budget)
```

**Searching listings:**
```
User: What penthouses are available in Fontvieille?

Bot: Found 3 penthouses in Fontvieille:
     1. 5 rooms - 8.5M € - 280m² - Parking, Sea view
     2. 4 rooms - 6.2M € - 195m² - Parking
     3. 3 rooms - 4.8M € - 150m² - Furnished
```

**Market stats:**
```
User: How's the Monaco market looking?

Bot: Monaco Market Overview:
     - 247 active listings (182 sales, 65 rentals)
     - 12 new in last 24 hours

     Sales by district:
     - Monte-Carlo: 45 (avg 4.2M €)
     - Larvotto: 38 (avg 3.8M €)
     - Fontvieille: 29 (avg 2.9M €)
     ...
```

## Keeping Existing Telegram Bot

You can run both OpenClaw and the original Monibot Telegram bot simultaneously:

- **Original bot**: Structured `/add`, `/buyers`, `/remove` commands
- **OpenClaw**: Natural language on a different bot account

This lets you migrate gradually or offer both interfaces.

## Disabling Original Bot

To fully switch to OpenClaw, remove or comment out in `routes.rb`:

```ruby
# post "telegram/webhook" => "telegram_webhooks#create"
```

And stop sending the webhook URL to Telegram.
