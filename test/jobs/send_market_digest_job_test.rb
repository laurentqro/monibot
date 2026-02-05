require "test_helper"
require "minitest/mock"

class SendMarketDigestJobTest < ActiveSupport::TestCase
  def setup
    @agent1 = Agent.create!(telegram_id: "111", name: "Agent One", approved: true)
    @agent2 = Agent.create!(telegram_id: "222", name: "Agent Two", approved: true)
  end

  test "sends digest to all agents" do
    create_listing
    sent_to = []

    fake_api = build_fake_api { |chat_id:, **| sent_to << chat_id }

    Telegram.stub(:bot, build_fake_bot(fake_api)) do
      SendMarketDigestJob.perform_now
    end

    assert_equal %w[111 222].sort, sent_to.sort
  end

  test "skips when no listings exist" do
    fake_api = build_fake_api { raise "should not be called" }

    Telegram.stub(:bot, build_fake_bot(fake_api)) do
      SendMarketDigestJob.perform_now
    end

    assert_equal 0, MarketDigest.count
  end

  test "continues after one agent fails" do
    create_listing

    call_count = 0
    fake_api = build_fake_api do |**_|
      call_count += 1
      raise "Telegram error" if call_count == 1
    end

    Telegram.stub(:bot, build_fake_bot(fake_api)) do
      SendMarketDigestJob.perform_now
    end

    assert_equal 2, call_count
  end

  test "does not send digest to unapproved agents" do
    create_listing
    unapproved = Agent.create!(telegram_id: "333", name: "Unapproved", approved: false)
    sent_to = []

    fake_api = build_fake_api { |chat_id:, **| sent_to << chat_id }

    Telegram.stub(:bot, build_fake_bot(fake_api)) do
      SendMarketDigestJob.perform_now
    end

    assert_includes sent_to, "111"
    assert_includes sent_to, "222"
    refute_includes sent_to, "333"
  end

  test "creates a MarketDigest record" do
    create_listing

    fake_api = build_fake_api { |**_| }

    Telegram.stub(:bot, build_fake_bot(fake_api)) do
      SendMarketDigestJob.perform_now
    end

    assert_equal 1, MarketDigest.count
    assert MarketDigest.last.data.key?("total_active")
  end

  private

  def create_listing(attrs = {})
    Listing.create!({
      external_id: SecureRandom.uuid,
      source: :scraped,
      visibility: :shared,
      transaction_type: :sale,
      property_type: "apartment",
      district: "Monte-Carlo",
      url: "https://example.com/listing",
      synced_at: Time.current
    }.merge(attrs))
  end

  def build_fake_api(&block)
    api = Object.new
    api.define_singleton_method(:send_message, &block)
    api
  end

  def build_fake_bot(api)
    bot = Object.new
    bot.define_singleton_method(:api) { api }
    bot
  end
end
