# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Monibot is a Monaco real estate matching bot. It scrapes property listings from chambre-immobiliere-monaco.mc, matches them against buyer criteria, and sends notifications via Telegram.

## Commands

```bash
# Run tests
bin/rails test                           # All tests
bin/rails test test/services/matching_service_test.rb  # Single file

# Database
bin/rails db:migrate                     # Run migrations
bin/rails db:test:prepare                # Prepare test database

# Console and runners
bin/rails console                        # Interactive console
bin/rails runner "SyncListingsJob.perform_now"  # Run sync manually

# Background jobs (Solid Queue)
bin/jobs                                 # Start job worker

# Telegram webhook management
bin/rails telegram:setup_webhook WEBHOOK_URL=https://your-domain.com
bin/rails telegram:webhook_info
bin/rails telegram:delete_webhook
```

## Architecture

### Data Flow

1. `IncrementalSyncListingsJob` runs every 2 minutes (first page only, fast new-listing detection)
2. `SyncListingsJob` runs every hour (full sync, configured in `config/recurring.yml`)
3. `CimScraper` fetches listings from CIM Monaco website with rate limiting
4. `ListingSyncService` upserts listings by `external_id`
5. `ProcessMatchesJob` finds new matches using `MatchingService`
6. `TelegramNotifier` sends French notifications to agents (with listing photo when available)
7. `SendMarketDigestJob` sends weekly market digest every Monday at 8am

### Key Services

- **CimScraper** (`app/services/cim_scraper.rb`): Web scraper for chambre-immobiliere-monaco.mc. Parses `<article data-id>` elements within `div.results.grid`. Extracts thumbnail images from `div.head img`. Rate-limited at 2 req/sec.

- **MatchingService** (`app/services/matching_service.rb`): Matches buyers to listings. Uses 10% soft margins for price/area (flags near-misses without rejecting). Returns `Match` objects with `flags` array for warnings.

- **MarketDigestFormatter** (`app/services/market_digest_formatter.rb`): Formats weekly market stats (price/m² by district, new listing velocity, supply breakdown, rental yields) as HTML for Telegram.

- **BotController** (`app/telegram/bot_controller.rb`): Handles Telegram commands. Stores conversation state in Rails.cache. Invite code required for access. Commands: `/ajouter`, `/alertes`, `/supprimer`.

### Models

- `Agent` (has `approved` flag, set via invite code) → has_many `Buyer` → has_many `BuyerPropertyType`, `BuyerDistrict`
- `Listing` (includes `thumbnail_url`) → has_many `Notification` (for deduplication)
- `MarketDigest` — weekly computed market statistics
- Enums: `transaction_type` (sale/rental), `source` (scraped/manual), `visibility` (shared/private_listing)

### Configuration

- Telegram token: `Rails.application.credentials.dig(:telegram, :bot_token)` or `ENV["TELEGRAM_BOT_TOKEN"]`
- Webhook endpoint: `POST /telegram/webhook`
