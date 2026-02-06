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

1. `SyncListingsJob` runs every hour (configured in `config/recurring.yml`)
2. `CimScraper` fetches listings from CIM Monaco website with rate limiting
3. `ListingSyncService` upserts listings by `external_id`
4. `ProcessMatchesJob` finds new matches using `MatchingService`
5. `TelegramNotifier` sends French notifications to agents (with listing photo when available)

### Key Services

- **CimScraper** (`app/services/cim_scraper.rb`): Web scraper for chambre-immobiliere-monaco.mc. Parses `<article data-id>` elements within `div.results.grid`. Extracts thumbnail images from `div.head img`. Rate-limited at 2 req/sec.

- **MatchingService** (`app/services/matching_service.rb`): Matches buyers to listings. Uses 10% soft margins for price/area (flags near-misses without rejecting). Returns `Match` objects with `flags` array for warnings.

- **BotController** (`app/telegram/bot_controller.rb`): Handles Telegram commands. Stores conversation state in Rails.cache. Commands: `/ajouter`, `/alertes`, `/supprimer`.

### Models

- `Agent` → has_many `Buyer` → has_many `BuyerPropertyType`, `BuyerDistrict`
- `Listing` → has_many `Notification` (for deduplication)
- Enums: `transaction_type` (sale/rental), `source` (scraped/manual), `visibility` (shared/private_listing)

### Configuration

- Telegram token: `Rails.application.credentials.dig(:telegram, :bot_token)` or `ENV["TELEGRAM_BOT_TOKEN"]`
- Webhook endpoint: `POST /telegram/webhook`
