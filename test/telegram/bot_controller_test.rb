require "test_helper"

class BotControllerTest < ActiveSupport::TestCase
  INVITE_CODE = "test-secret-code"

  def setup
    @controller = BotController.new
    @sent_messages = []
    @answered_callbacks = []

    Rails.application.config.invite_code = INVITE_CODE
  end

  # --- Unapproved user is blocked ---

  test "unapproved user is blocked from /ajouter" do
    Agent.create!(telegram_id: "100", name: "Pending", approved: false)

    stub_telegram do
      @controller.handle_update(build_message_update(100, "/ajouter"))
    end

    assert_equal 1, @sent_messages.size
    assert_match(/réservé aux membres CIM/, @sent_messages.first[:text])
  end

  test "unapproved user is blocked from /alertes" do
    Agent.create!(telegram_id: "100", name: "Pending", approved: false)

    stub_telegram do
      @controller.handle_update(build_message_update(100, "/alertes"))
    end

    assert_match(/réservé aux membres CIM/, @sent_messages.first[:text])
  end

  test "unapproved user is blocked from /supprimer" do
    Agent.create!(telegram_id: "100", name: "Pending", approved: false)

    stub_telegram do
      @controller.handle_update(build_message_update(100, "/supprimer"))
    end

    assert_match(/réservé aux membres CIM/, @sent_messages.first[:text])
  end

  test "unknown user is blocked from commands" do
    stub_telegram do
      @controller.handle_update(build_message_update(999, "/alertes"))
    end

    assert_match(/réservé aux membres CIM/, @sent_messages.first[:text])
  end

  test "callback queries are blocked for unapproved users" do
    Agent.create!(telegram_id: "100", name: "Pending", approved: false)

    stub_telegram do
      @controller.handle_update(build_callback_update(100, "sale"))
    end

    assert_equal 1, @sent_messages.size
    assert_match(/réservé aux membres CIM/, @sent_messages.first[:text])
  end

  # --- /start without code ---

  test "/start without code shows activation instructions" do
    stub_telegram do
      @controller.handle_update(build_message_update(100, "/start"))
    end

    assert_equal 1, @sent_messages.size
    assert_match(/réservé aux membres CIM/, @sent_messages.first[:text])
  end

  # --- /start with wrong code ---

  test "/start with wrong code is rejected" do
    stub_telegram do
      @controller.handle_update(build_message_update(100, "/start WRONGCODE"))
    end

    assert_equal 1, @sent_messages.size
    assert_match(/Code invalide/, @sent_messages.first[:text])
    assert_nil Agent.find_by(telegram_id: "100")
  end

  # --- /start with correct code activates new agent ---

  test "/start with correct code activates new agent" do
    stub_telegram do
      @controller.handle_update(build_message_update(100, "/start #{INVITE_CODE}"))
    end

    agent = Agent.find_by(telegram_id: "100")
    assert agent
    assert agent.approved?
    assert_match(/Bienvenue/, @sent_messages.first[:text])
  end

  # --- /start with correct code activates existing unapproved agent ---

  test "/start with correct code activates existing unapproved agent" do
    agent = Agent.create!(telegram_id: "100", name: "Existing", approved: false)

    stub_telegram do
      @controller.handle_update(build_message_update(100, "/start #{INVITE_CODE}"))
    end

    agent.reload
    assert agent.approved?
    assert_match(/Bienvenue/, @sent_messages.first[:text])
  end

  # --- Already-approved agent sending /start gets help ---

  test "approved agent sending /start gets help" do
    Agent.create!(telegram_id: "100", name: "Approved", approved: true)

    stub_telegram do
      @controller.handle_update(build_message_update(100, "/start"))
    end

    assert_equal 1, @sent_messages.size
    assert_match(/Monibot/, @sent_messages.first[:text])
  end

  test "approved agent sending /start with code still gets help" do
    Agent.create!(telegram_id: "100", name: "Approved", approved: true)

    stub_telegram do
      @controller.handle_update(build_message_update(100, "/start #{INVITE_CODE}"))
    end

    assert_match(/Monibot/, @sent_messages.first[:text])
  end

  # --- Approved user can use commands ---

  test "approved user can use /aide" do
    Agent.create!(telegram_id: "100", name: "Approved", approved: true)

    stub_telegram do
      @controller.handle_update(build_message_update(100, "/aide"))
    end

    assert_match(/Monibot/, @sent_messages.first[:text])
  end

  # --- Reply keyboard button taps ---

  test "tapping Ajouter button triggers add flow" do
    Agent.create!(telegram_id: "100", name: "Approved", approved: true)

    stub_telegram do
      @controller.handle_update(build_message_update(100, "➕ Ajouter"))
    end

    assert_equal 1, @sent_messages.size
    assert_match(/nom du client/, @sent_messages.first[:text])
  end

  test "tapping Alertes button triggers list buyers" do
    Agent.create!(telegram_id: "100", name: "Approved", approved: true)

    stub_telegram do
      @controller.handle_update(build_message_update(100, "📋 Alertes"))
    end

    assert_equal 1, @sent_messages.size
    assert_match(/Aucune alerte active/, @sent_messages.first[:text])
  end

  test "tapping Supprimer button triggers remove flow" do
    Agent.create!(telegram_id: "100", name: "Approved", approved: true)

    stub_telegram do
      @controller.handle_update(build_message_update(100, "🗑 Supprimer"))
    end

    assert_equal 1, @sent_messages.size
    assert_match(/Aucune alerte à supprimer/, @sent_messages.first[:text])
  end

  test "button tap cancels in-progress conversation" do
    Agent.create!(telegram_id: "100", name: "Approved", approved: true)

    stub_telegram do
      # Start add flow
      @controller.handle_update(build_message_update(100, "/ajouter"))
      assert_match(/nom du client/, @sent_messages.last[:text])

      # Tap Alertes mid-flow — should cancel conversation and list buyers
      @controller.handle_update(build_message_update(100, "📋 Alertes"))
      assert_match(/Aucune alerte active/, @sent_messages.last[:text])

      # Sending free text should now show fallback (no active conversation)
      @controller.handle_update(build_message_update(100, "random text"))
      assert_match(/boutons ci-dessous/, @sent_messages.last[:text])
    end
  end

  test "help message includes persistent reply keyboard" do
    Agent.create!(telegram_id: "100", name: "Approved", approved: true)

    stub_telegram do
      @controller.handle_update(build_message_update(100, "/aide"))
    end

    markup = @sent_messages.first[:reply_markup]
    assert_instance_of Telegram::Bot::Types::ReplyKeyboardMarkup, markup
    assert markup.resize_keyboard
    assert markup.is_persistent
  end

  test "activation message includes reply keyboard" do
    stub_telegram do
      @controller.handle_update(build_message_update(100, "/start #{INVITE_CODE}"))
    end

    assert_match(/Bienvenue/, @sent_messages.first[:text])
    assert_instance_of Telegram::Bot::Types::ReplyKeyboardMarkup, @sent_messages.first[:reply_markup]
  end

  private

  def build_message_update(chat_id, text)
    Telegram::Bot::Types::Update.new(
      "update_id" => rand(100_000),
      "message" => {
        "message_id" => rand(100_000),
        "chat" => { "id" => chat_id, "type" => "private" },
        "text" => text,
        "date" => Time.current.to_i
      }
    )
  end

  def build_callback_update(chat_id, data)
    Telegram::Bot::Types::Update.new(
      "update_id" => rand(100_000),
      "callback_query" => {
        "id" => rand(100_000).to_s,
        "data" => data,
        "from" => { "id" => chat_id, "is_bot" => false, "first_name" => "Test" },
        "chat_instance" => "test",
        "message" => {
          "message_id" => rand(100_000),
          "chat" => { "id" => chat_id, "type" => "private" },
          "text" => "Previous message",
          "date" => Time.current.to_i
        }
      }
    )
  end

  def stub_telegram(&block)
    api = Object.new
    api.define_singleton_method(:send_message) { |**kwargs| @sent_messages << kwargs }
    api.define_singleton_method(:answer_callback_query) { |**kwargs| @answered_callbacks << kwargs }
    # Capture instance variables in the closure
    sent = @sent_messages
    answered = @answered_callbacks
    api.define_singleton_method(:send_message) { |**kwargs| sent << kwargs }
    api.define_singleton_method(:answer_callback_query) { |**kwargs| answered << kwargs }

    bot = Object.new
    bot.define_singleton_method(:api) { api }

    Telegram.stub(:bot, bot, &block)
  end
end
