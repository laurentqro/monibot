# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_02_06_011232) do
  create_table "agents", force: :cascade do |t|
    t.boolean "approved", default: false, null: false
    t.datetime "created_at", null: false
    t.string "locale", default: "fr"
    t.string "name"
    t.string "telegram_id"
    t.datetime "updated_at", null: false
    t.index ["telegram_id"], name: "index_agents_on_telegram_id", unique: true
  end

  create_table "buyer_districts", force: :cascade do |t|
    t.integer "buyer_id", null: false
    t.datetime "created_at", null: false
    t.string "district"
    t.datetime "updated_at", null: false
    t.index ["buyer_id"], name: "index_buyer_districts_on_buyer_id"
  end

  create_table "buyer_property_types", force: :cascade do |t|
    t.integer "buyer_id", null: false
    t.datetime "created_at", null: false
    t.string "property_type"
    t.datetime "updated_at", null: false
    t.index ["buyer_id"], name: "index_buyer_property_types_on_buyer_id"
  end

  create_table "buyers", force: :cascade do |t|
    t.boolean "active", default: true
    t.integer "agent_id", null: false
    t.integer "area_max_sqm"
    t.integer "area_min_sqm"
    t.datetime "created_at", null: false
    t.boolean "furnished_required"
    t.boolean "mixed_use_allowed"
    t.string "name"
    t.boolean "parking_required"
    t.string "phone"
    t.integer "price_max"
    t.integer "price_min"
    t.integer "rooms_max"
    t.integer "rooms_min"
    t.integer "transaction_type"
    t.datetime "updated_at", null: false
    t.index ["agent_id"], name: "index_buyers_on_agent_id"
  end

  create_table "listings", force: :cascade do |t|
    t.string "agency_name"
    t.integer "agent_id"
    t.integer "area_sqm"
    t.integer "bathrooms"
    t.datetime "created_at", null: false
    t.string "district"
    t.string "external_id"
    t.boolean "furnished"
    t.boolean "has_parking"
    t.string "image_url"
    t.boolean "mixed_use"
    t.integer "price"
    t.string "property_type"
    t.integer "rooms"
    t.integer "source"
    t.datetime "synced_at"
    t.integer "transaction_type"
    t.datetime "updated_at", null: false
    t.string "url"
    t.integer "visibility"
    t.index ["agent_id"], name: "index_listings_on_agent_id"
    t.index ["external_id"], name: "index_listings_on_external_id", unique: true
  end

  create_table "market_digests", force: :cascade do |t|
    t.datetime "computed_at", null: false
    t.datetime "created_at", null: false
    t.text "data", null: false
    t.datetime "updated_at", null: false
    t.index ["computed_at"], name: "index_market_digests_on_computed_at"
  end

  create_table "notifications", force: :cascade do |t|
    t.integer "buyer_id", null: false
    t.datetime "created_at", null: false
    t.integer "listing_id", null: false
    t.datetime "sent_at"
    t.datetime "updated_at", null: false
    t.index ["buyer_id", "listing_id"], name: "index_notifications_on_buyer_id_and_listing_id", unique: true
    t.index ["buyer_id"], name: "index_notifications_on_buyer_id"
    t.index ["listing_id"], name: "index_notifications_on_listing_id"
  end

  add_foreign_key "buyer_districts", "buyers"
  add_foreign_key "buyer_property_types", "buyers"
  add_foreign_key "buyers", "agents"
  add_foreign_key "listings", "agents"
  add_foreign_key "notifications", "buyers"
  add_foreign_key "notifications", "listings"
end
