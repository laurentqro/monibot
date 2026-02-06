# Monibot

Monaco real estate matching bot that automatically scrapes property listings, matches them against buyer criteria, and sends notifications via Telegram.

## Features

- **Automated Scraping**: Fetches listings from [Chambre Immobilière de Monaco](https://www.chambre-immobiliere-monaco.mc) with incremental sync every 2 minutes and full sync every hour
- **Smart Matching**: Matches buyers to listings with 10% soft margins for price and area (flags near-misses without rejecting)
- **Telegram Bot**: Agents manage buyer criteria through conversational commands
- **French Notifications**: Sends detailed property alerts with listing photos, match criteria, and warnings
- **Weekly Market Digest**: Automated Monday digest with price/m², new listing velocity, supply by district, and rental yields
- **Invite Code Access Control**: Restricted access for CIM members via invite code

## Architecture

```
┌──────────────────────┐     ┌──────────────────┐     ┌─────────────────┐
│ IncrementalSyncJob   │────▶│  ListingSyncService │────▶│    Listings     │
│ (every 2 min)        │     │                    │     │   (database)    │
├──────────────────────┤     └──────────────────┘     └────────┬────────┘
│ SyncListingsJob      │                                       │
│ (full sync, hourly)  │                                       ▼
└──────────────────────┘     ┌──────────────────┐     ┌─────────────────┐
                             │  MatchingService  │◀────│ ProcessMatchesJob│
┌──────────────────────┐     │   (10% margins)   │     │                  │
│ SendMarketDigestJob  │     └────────┬─────────┘     └─────────────────┘
│ (weekly, Mondays)    │              │
└──────────────────────┘              ▼
                             ┌──────────────────┐
                             │ TelegramNotifier  │
                             │  (photos + flags) │
                             └──────────────────┘
```

### Data Model

```
Agent (telegram_id, name, locale, approved)
  └─▶ Buyer (criteria: transaction_type, rooms, price, area, etc.)
        ├─▶ BuyerPropertyType (apartment, villa, penthouse, etc.)
        ├─▶ BuyerDistrict (Monte-Carlo, Larvotto, etc.)
        └─▶ Notification (tracks sent alerts to prevent duplicates)

Listing (external_id, property details, thumbnail_url, synced_at)
  └─▶ Notification

MarketDigest (weekly computed market stats: price/m², velocity, supply, yields)
```

## Requirements

- Ruby 3.3.5
- SQLite3
- Telegram Bot Token

## Setup

### 1. Clone and install dependencies

```bash
git clone <repository-url>
cd monibot
bundle install
```

### 2. Configure Telegram bot token

Using Rails credentials (recommended):

```bash
bin/rails credentials:edit
```

Add:

```yaml
telegram:
  bot_token: "your-telegram-bot-token"
```

Or via environment variable:

```bash
export TELEGRAM_BOT_TOKEN="your-telegram-bot-token"
```

### 3. Setup database

```bash
bin/rails db:create db:migrate
```

### 4. Configure Telegram webhook

```bash
bin/rails telegram:setup_webhook WEBHOOK_URL=https://your-domain.com/telegram/webhook
```

Verify webhook:

```bash
bin/rails telegram:webhook_info
```

## Running the Application

### Development

Start the server and background jobs:

```bash
# Terminal 1: Web server
bin/rails server

# Terminal 2: Background jobs
bin/jobs
```

### Production

Using Kamal:

```bash
kamal setup
kamal deploy
```

The application runs Solid Queue in-process with Puma for simpler deployment.

## Telegram Commands

| Command | Description |
|---------|-------------|
| `/start`, `/demarrer`, `/aide` | Show help message |
| `/ajouter` | Start alert creation wizard |
| `/alertes` | List active alerts |
| `/supprimer` | Remove an alert |

### Adding an Alert

The `/ajouter` command walks through:

1. Buyer name
2. Contact phone
3. Transaction type (Vente/Location)
4. Property types (multi-select: apartment, villa, penthouse, duplex, studio, commercial)
5. Districts (multi-select from 10 Monaco districts)
6. Room requirements (min/max)
7. Budget (min/max, supports "1.5M" or "1500000" formats)
8. Minimum area (m²)
9. Parking required?
10. Furnished required?

## Matching Logic

The `MatchingService` matches buyers to listings:

| Criteria | Match Type |
|----------|------------|
| Transaction type | Exact match required |
| Property type | Must match one of buyer's selections (if specified) |
| District | Must match one of buyer's selections (if specified) |
| Rooms | Hard boundaries (no margin) |
| Price | 10% soft margin (flags but doesn't reject near-misses) |
| Area | 10% soft margin (flags but doesn't reject near-misses) |
| Parking | If required, listing must have it |
| Furnished | If required, listing must be furnished |
| Mixed use | If not allowed, listing cannot be mixed use |

### Soft Margins

For price and area, the service uses a 10% tolerance:
- If a listing is within 10% of the buyer's budget/area limits, it matches but with a warning flag
- Example: Buyer max budget 1M€, listing at 1.05M€ → matches with "⚠️ Prix légèrement au-dessus" flag

## Monaco Districts

The scraper recognizes these districts:

- Fontvieille
- Condamine
- Monte-Carlo
- Larvotto
- Carré d'or
- Moneghetti
- Jardin Exotique
- Port
- La Rousse
- Saint Roman

## Commands Reference

```bash
# Run tests
bin/rails test                                        # All tests
bin/rails test test/services/matching_service_test.rb # Single file

# Database
bin/rails db:migrate        # Run migrations
bin/rails db:test:prepare   # Prepare test database

# Console
bin/rails console           # Interactive Rails console

# Manual sync
bin/rails runner "SyncListingsJob.perform_now"

# Background jobs
bin/jobs                    # Start job worker

# Telegram webhook
bin/rails telegram:setup_webhook WEBHOOK_URL=https://your-domain.com
bin/rails telegram:webhook_info
bin/rails telegram:delete_webhook
```

## Configuration Files

| File | Purpose |
|------|---------|
| `config/recurring.yml` | Scheduled jobs (incremental sync, full sync, digest) |
| `config/queue.yml` | Solid Queue settings |
| `config/deploy.yml` | Kamal deployment config |
| `config/credentials.yml.enc` | Encrypted secrets (Telegram token) |

## Tech Stack

- **Framework**: Rails 8.1.2
- **Database**: SQLite3
- **Background Jobs**: Solid Queue
- **Caching**: Solid Cache
- **HTTP Client**: HTTPX (with retry support)
- **Telegram**: telegram-bot-ruby
- **Deployment**: Kamal + Docker
- **Web Server**: Puma + Thruster

## Project Structure

```
app/
├── controllers/
│   └── telegram_webhooks_controller.rb  # Webhook endpoint
├── jobs/
│   ├── sync_listings_job.rb             # Full hourly scraping
│   ├── incremental_sync_listings_job.rb # Fast 2-min sync (first page only)
│   ├── process_matches_job.rb           # Match processing
│   └── send_market_digest_job.rb        # Weekly market digest
├── models/
│   ├── agent.rb                         # Telegram users
│   ├── buyer.rb                         # Buyer criteria
│   ├── listing.rb                       # Property listings
│   ├── market_digest.rb                 # Weekly market stats
│   └── notification.rb                  # Sent alerts (dedup)
├── services/
│   ├── cim_scraper.rb                   # CIM Monaco scraper
│   ├── listing_sync_service.rb          # Upsert listings
│   ├── matching_service.rb              # Match algorithm
│   ├── market_digest_formatter.rb       # Format weekly digest
│   └── telegram_notifier.rb             # Send alerts
└── telegram/
    └── bot_controller.rb                # Bot commands
```

## Testing

```bash
# Run all tests
bin/rails test

# Run with verbose output
bin/rails test -v

# Run specific test file
bin/rails test test/services/matching_service_test.rb
```

## Deployment

### Docker

Build and run locally:

```bash
docker build -t monibot .
docker run -p 3000:80 -e TELEGRAM_BOT_TOKEN=your-token monibot
```

### Kamal

```bash
# First-time setup
kamal setup

# Deploy
kamal deploy

# View logs
kamal logs

# Console access
kamal console
```

## Environment Variables

| Variable | Description | Required |
|----------|-------------|----------|
| `TELEGRAM_BOT_TOKEN` | Telegram Bot API token | Yes (or use credentials) |
| `RAILS_MASTER_KEY` | Key to decrypt credentials | Yes (for credentials) |
| `JOB_CONCURRENCY` | Number of job worker processes | No (default: 1) |
| `RAILS_MAX_THREADS` | Database connection pool size | No (default: 5) |

## License

Proprietary
