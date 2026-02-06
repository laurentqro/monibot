class BotController
  PROPERTY_TYPES = %w[apartment penthouse duplex villa commercial].freeze
  DISTRICTS = [
    "Fontvieille", "Condamine", "Monte-Carlo", "Larvotto",
    "Carré d'or", "Moneghetti", "Jardin Exotique", "Port",
    "La Rousse", "Saint Roman"
  ].freeze

  CONVERSATION_STEPS = %i[
    name phone transaction_type property_types districts
    rooms_min rooms_max price_min price_max area_min done
  ].freeze

  CONVERSATION_TTL = 1.hour

  MENU_BUTTONS = {
    "➕ Ajouter"   => :start_add_flow,
    "📋 Alertes"   => :list_buyers,
    "🗑 Supprimer" => :start_remove_flow
  }.freeze

  private

  def conversations
    Rails.cache
  end

  def get_conversation(chat_id)
    conversations.read("conversation:#{chat_id}")
  end

  def set_conversation(chat_id, data)
    conversations.write("conversation:#{chat_id}", data, expires_in: CONVERSATION_TTL)
  end

  def delete_conversation(chat_id)
    conversations.delete("conversation:#{chat_id}")
  end

  public

  def handle_update(update)
    message = update.message || update.callback_query&.message
    return unless message

    chat_id = message.chat.id
    text = update.message&.text || ""
    callback_data = update.callback_query&.data

    # /start always passes through so users can activate
    unless text.start_with?("/start")
      agent = Agent.find_by(telegram_id: chat_id.to_s)
      unless agent&.approved?
        send_unapproved_message(chat_id)
        return
      end
    end

    if callback_data
      handle_callback(chat_id, callback_data, update.callback_query.id)
    elsif text.start_with?("/")
      handle_command(chat_id, text)
    else
      handle_text_input(chat_id, text)
    end
  end

  private

  def handle_command(chat_id, text)
    parts = text.split
    command = parts.first.downcase

    case command
    when "/start"
      handle_start(chat_id, parts[1])
    when "/demarrer", "/aide"
      send_help(chat_id)
    when "/ajouter"
      start_add_flow(chat_id)
    when "/alertes"
      list_buyers(chat_id)
    when "/supprimer"
      start_remove_flow(chat_id)
    else
      send_message(chat_id, "Commande inconnue. Tapez /aide pour l'aide.")
    end
  end

  def handle_start(chat_id, code)
    agent = Agent.find_by(telegram_id: chat_id.to_s)

    if agent&.approved?
      send_help(chat_id)
      return
    end

    if code.blank?
      send_unapproved_message(chat_id)
      return
    end

    expected = Rails.application.config.invite_code.to_s
    unless ActiveSupport::SecurityUtils.secure_compare(code, expected)
      send_message(chat_id, "Code invalide. Contactez votre administrateur CIM pour obtenir le code d'accès.")
      return
    end

    agent = Agent.find_or_create_by!(telegram_id: chat_id.to_s) do |a|
      a.name = "Agent #{chat_id}"
    end
    agent.update!(approved: true)

    send_message(chat_id, "Bienvenue ! Votre accès a été activé. Tapez /aide pour découvrir les commandes.", reply_markup: main_reply_keyboard)
  end

  def send_unapproved_message(chat_id)
    text = <<~MSG
      Ce bot est réservé aux membres CIM.
      Pour activer votre accès, envoyez :
      /start <code d'invitation>
    MSG
    send_message(chat_id, text)
  end

  def send_help(chat_id)
    text = <<~MSG
      🏠 *Monibot - Veille Immobilière Monaco*

      Je surveille les nouvelles annonces sur le site de la CIM toutes les 2 minutes et vous alerte dès qu'un bien correspond aux critères de vos clients.

      Ajoutez vos premières alertes pour commencer.

      Créé par [Laurent Curau](https://laurentcurau.com) — développeur spécialisé dans l'immobilier à Monaco. Une idée d'outil ? hello@laurentcurau.com
    MSG
    send_message(chat_id, text, parse_mode: "Markdown", reply_markup: main_reply_keyboard)
  end

  def start_add_flow(chat_id)
    agent = find_or_create_agent(chat_id)
    set_conversation(chat_id, {
      step: :name,
      agent_id: agent.id,
      data: {}
    })
    send_message(chat_id, "Quel est le nom du client ?")
  end

  def handle_text_input(chat_id, text)
    if (handler = MENU_BUTTONS[text])
      delete_conversation(chat_id)
      send(handler, chat_id)
      return
    end

    conv = get_conversation(chat_id)
    return send_message(chat_id, "Utilisez les boutons ci-dessous pour interagir.", reply_markup: main_reply_keyboard) unless conv

    case conv[:step]
    when :name
      conv[:data][:name] = text
      conv[:step] = :phone
      set_conversation(chat_id, conv)
      send_message(chat_id, "Numéro de téléphone ?")

    when :phone
      conv[:data][:phone] = text
      conv[:step] = :transaction_type
      set_conversation(chat_id, conv)
      send_transaction_type_keyboard(chat_id)

    when :price_min
      conv[:data][:price_min] = parse_price(text)
      conv[:step] = :price_max
      set_conversation(chat_id, conv)
      send_message(chat_id, "Budget maximum en € ? (ou 'peu importe')")

    when :price_max
      conv[:data][:price_max] = parse_price(text) unless text.downcase.include?("importe")
      conv[:step] = :area_min
      set_conversation(chat_id, conv)
      send_message(chat_id, "Surface minimum en m² ? (ou 'peu importe')")

    when :area_min
      conv[:data][:area_min_sqm] = text.to_i if text.match?(/\d/)
      conv[:step] = :parking
      set_conversation(chat_id, conv)
      send_parking_keyboard(chat_id)
    end
  end

  def handle_callback(chat_id, data, callback_id)
    answer_callback(callback_id)
    conv = get_conversation(chat_id)

    unless conv
      # Handle stale inline keyboards (e.g. after cache expiry or app restart)
      if data == "cancel" || data.start_with?("remove_")
        send_message(chat_id, "Session expirée. Veuillez réessayer.", reply_markup: main_reply_keyboard)
      end
      return
    end

    case conv[:step]
    when :transaction_type
      conv[:data][:transaction_type] = data.to_sym
      conv[:step] = :property_types
      conv[:data][:property_types] = []
      msg = send_property_types_keyboard(chat_id, conv[:data][:property_types])
      conv[:message_id] = msg&.message_id
      set_conversation(chat_id, conv)

    when :property_types
      if data == "done"
        conv[:step] = :districts
        conv[:data][:districts] = []
        msg = send_districts_keyboard(chat_id, conv[:data][:districts])
        conv[:message_id] = msg&.message_id
        set_conversation(chat_id, conv)
      else
        toggle_selection(conv[:data][:property_types], data)
        set_conversation(chat_id, conv)
        update_property_types_keyboard(chat_id, conv[:message_id], conv[:data][:property_types])
      end

    when :districts
      if data == "done"
        conv[:step] = :rooms_min
        set_conversation(chat_id, conv)
        send_rooms_keyboard(chat_id, :min)
      else
        toggle_selection(conv[:data][:districts], data)
        set_conversation(chat_id, conv)
        update_districts_keyboard(chat_id, conv[:message_id], conv[:data][:districts])
      end

    when :rooms_min
      conv[:data][:rooms_min] = data.to_i if data != "any"
      conv[:step] = :rooms_max
      set_conversation(chat_id, conv)
      send_rooms_keyboard(chat_id, :max)

    when :rooms_max
      conv[:data][:rooms_max] = data.to_i if data != "any"
      conv[:step] = :price_min
      set_conversation(chat_id, conv)
      send_message(chat_id, "Budget minimum en € ? (ou 'peu importe')")

    when :parking
      conv[:data][:parking_required] = (data == "yes") if data != "any"
      conv[:step] = :furnished
      set_conversation(chat_id, conv)
      send_furnished_keyboard(chat_id)

    when :furnished
      conv[:data][:furnished_required] = (data == "yes") if data != "any"
      save_buyer(chat_id, conv)

    when :select_remove
      if data == "cancel"
        delete_conversation(chat_id)
        send_message(chat_id, "Suppression annulée.", reply_markup: main_reply_keyboard)
      elsif data.start_with?("remove_")
        buyer_id = data.delete_prefix("remove_").to_i
        agent = Agent.find_by(telegram_id: chat_id.to_s)
        buyer = agent&.buyers&.find_by(id: buyer_id)

        if buyer
          buyer.update!(active: false)
          delete_conversation(chat_id)
          send_message(chat_id, "Alerte pour *#{buyer.name}* supprimée.", parse_mode: "Markdown", reply_markup: main_reply_keyboard)
        else
          delete_conversation(chat_id)
          send_message(chat_id, "Alerte introuvable.", reply_markup: main_reply_keyboard)
        end
      end

    else
      Rails.logger.warn "[BotController] Unhandled callback step=#{conv[:step]} data=#{data} chat_id=#{chat_id}"
    end
  end

  def save_buyer(chat_id, conv)
    data = conv[:data]
    agent = Agent.find(conv[:agent_id])

    buyer = agent.buyers.create!(
      name: data[:name],
      phone: data[:phone],
      transaction_type: data[:transaction_type],
      rooms_min: data[:rooms_min],
      rooms_max: data[:rooms_max],
      price_min: data[:price_min],
      price_max: data[:price_max],
      area_min_sqm: data[:area_min_sqm],
      parking_required: data[:parking_required],
      furnished_required: data[:furnished_required]
    )

    data[:property_types]&.each do |pt|
      buyer.buyer_property_types.create!(property_type: pt)
    end

    data[:districts]&.each do |d|
      buyer.buyer_districts.create!(district: d)
    end

    delete_conversation(chat_id)
    send_buyer_confirmation(chat_id, buyer)
  end

  def send_buyer_confirmation(chat_id, buyer)
    types = buyer.property_types.any? ? buyer.property_types.join(", ") : "Tous types"
    districts = buyer.districts.any? ? buyer.districts.join(", ") : "Tous quartiers"

    text = <<~MSG
      ✓ Client ajouté !

      *#{buyer.name}* · #{buyer.phone}
      #{buyer.sale? ? "Achat" : "Location"} · #{types}
      #{districts}
      #{format_rooms(buyer)} · #{format_price(buyer)} · #{format_area(buyer)}
      #{format_requirements(buyer)}
    MSG

    send_message(chat_id, text, parse_mode: "Markdown", reply_markup: main_reply_keyboard)
  end

  def list_buyers(chat_id)
    agent = Agent.find_by(telegram_id: chat_id.to_s)
    unless agent
      send_message(chat_id, "Aucune alerte enregistrée. Utilisez le bouton Ajouter pour commencer.", reply_markup: main_reply_keyboard)
      return
    end

    buyers = agent.buyers.active.includes(:buyer_property_types, :buyer_districts)
    if buyers.empty?
      send_message(chat_id, "Aucune alerte active.", reply_markup: main_reply_keyboard)
      return
    end

    text = "Vos alertes (#{buyers.count} actives) :\n\n"
    buyers.each.with_index(1) do |buyer, i|
      districts = buyer.districts.any? ? buyer.districts.join(", ") : "Tous quartiers"
      text += "#{i}. *#{buyer.name}*\n"
      text += "   #{buyer.sale? ? "Achat" : "Location"} · #{districts}\n"
      text += "   #{format_rooms(buyer)} · #{format_price(buyer)}\n\n"
    end

    send_message(chat_id, text, parse_mode: "Markdown", reply_markup: main_reply_keyboard)
  end

  def start_remove_flow(chat_id)
    agent = Agent.find_by(telegram_id: chat_id.to_s)
    buyers = agent&.buyers&.active || []

    if buyers.empty?
      send_message(chat_id, "Aucune alerte à supprimer.", reply_markup: main_reply_keyboard)
      return
    end

    set_conversation(chat_id, { step: :select_remove, buyers: buyers.pluck(:id, :name) })

    keyboard = buyers.map { |b| [{ text: b.name, callback_data: "remove_#{b.id}" }] }
    keyboard << [{ text: "Annuler", callback_data: "cancel" }]

    send_message(chat_id, "Quelle alerte supprimer ?", reply_markup: inline_keyboard(keyboard))
  end

  # Keyboard helpers
  def send_transaction_type_keyboard(chat_id)
    keyboard = [
      [{ text: "Achat", callback_data: "sale" }, { text: "Location", callback_data: "rental" }]
    ]
    send_message(chat_id, "Achat ou location ?", reply_markup: inline_keyboard(keyboard))
  end

  def send_property_types_keyboard(chat_id, selected)
    send_message(chat_id, "Types de biens ? (sélectionnez puis Terminé)", reply_markup: property_types_markup(selected))
  end

  def update_property_types_keyboard(chat_id, message_id, selected)
    return unless message_id
    edit_message_reply_markup(chat_id, message_id, property_types_markup(selected))
  end

  def property_types_markup(selected)
    keyboard = PROPERTY_TYPES.map do |pt|
      mark = selected.include?(pt) ? "✓ " : ""
      [{ text: "#{mark}#{pt.capitalize}", callback_data: pt }]
    end
    keyboard << [{ text: "Terminé ➔", callback_data: "done" }]
    inline_keyboard(keyboard)
  end

  def send_districts_keyboard(chat_id, selected)
    send_message(chat_id, "Quartiers ? (sélectionnez puis Terminé)", reply_markup: districts_markup(selected))
  end

  def update_districts_keyboard(chat_id, message_id, selected)
    return unless message_id
    edit_message_reply_markup(chat_id, message_id, districts_markup(selected))
  end

  def districts_markup(selected)
    keyboard = DISTRICTS.map do |d|
      mark = selected.include?(d) ? "✓ " : ""
      [{ text: "#{mark}#{d}", callback_data: d }]
    end
    keyboard << [{ text: "Terminé ➔", callback_data: "done" }]
    inline_keyboard(keyboard)
  end

  def send_rooms_keyboard(chat_id, type)
    label = type == :min ? "minimum" : "maximum"
    keyboard = [
      [
        { text: "Studio", callback_data: "0" },
        { text: "1", callback_data: "1" },
        { text: "2", callback_data: "2" },
        { text: "3", callback_data: "3" }
      ],
      [
        { text: "4", callback_data: "4" },
        { text: "5", callback_data: "5" },
        { text: "5+", callback_data: "6" },
        { text: "Peu importe", callback_data: "any" }
      ]
    ]
    send_message(chat_id, "Nombre de pièces #{label} ?", reply_markup: inline_keyboard(keyboard))
  end

  def send_parking_keyboard(chat_id)
    keyboard = [
      [
        { text: "Oui", callback_data: "yes" },
        { text: "Non", callback_data: "no" },
        { text: "Peu importe", callback_data: "any" }
      ]
    ]
    send_message(chat_id, "Parking requis ?", reply_markup: inline_keyboard(keyboard))
  end

  def send_furnished_keyboard(chat_id)
    keyboard = [
      [
        { text: "Oui", callback_data: "yes" },
        { text: "Non", callback_data: "no" },
        { text: "Peu importe", callback_data: "any" }
      ]
    ]
    send_message(chat_id, "Meublé ?", reply_markup: inline_keyboard(keyboard))
  end

  # Formatting helpers
  def format_rooms(buyer)
    min = buyer.rooms_min
    max = buyer.rooms_max
    return "Toutes pièces" if min.nil? && max.nil?
    return "#{min}+ pièces" if max.nil?
    return "#{max} pièces max" if min.nil?
    "#{min}-#{max} pièces"
  end

  def format_price(buyer)
    min = buyer.price_min
    max = buyer.price_max
    return "Tout budget" if min.nil? && max.nil?

    format_amount = ->(n) { n >= 1_000_000 ? "#{n / 1_000_000.0}M €" : "#{n / 1000}K €" }

    return "#{format_amount.call(min)}+" if max.nil?
    return "max #{format_amount.call(max)}" if min.nil?
    "#{format_amount.call(min)}-#{format_amount.call(max)}"
  end

  def format_area(buyer)
    buyer.area_min_sqm ? "#{buyer.area_min_sqm}+ m²" : "Toute surface"
  end

  def format_requirements(buyer)
    reqs = []
    reqs << "Parking requis" if buyer.parking_required
    reqs << "Meublé requis" if buyer.furnished_required
    reqs.any? ? reqs.join(" · ") : ""
  end

  def toggle_selection(array, item)
    array.include?(item) ? array.delete(item) : array.push(item)
  end

  def parse_price(text)
    return nil if text.downcase.include?("importe")

    # Handle formats like "1.5M", "1,500,000", "1500000"
    text = text.gsub(/[^\d.,]/, "")
    if text.include?("M") || text.include?("m")
      (text.to_f * 1_000_000).to_i
    else
      text.gsub(/[,.]/, "").to_i
    end
  end

  def find_or_create_agent(chat_id)
    Agent.find_or_create_by!(telegram_id: chat_id.to_s) do |agent|
      agent.name = "Agent #{chat_id}"
    end
  end

  # Telegram API helpers
  def send_message(chat_id, text, parse_mode: nil, reply_markup: nil)
    Telegram.bot.api.send_message(
      chat_id:,
      text:,
      parse_mode:,
      reply_markup:
    )
  end

  def answer_callback(callback_id)
    Telegram.bot.api.answer_callback_query(callback_query_id: callback_id)
  end

  def edit_message_reply_markup(chat_id, message_id, reply_markup)
    Telegram.bot.api.edit_message_reply_markup(
      chat_id:,
      message_id:,
      reply_markup:
    )
  end

  def inline_keyboard(buttons)
    Telegram::Bot::Types::InlineKeyboardMarkup.new(inline_keyboard: buttons)
  end

  def main_reply_keyboard
    Telegram::Bot::Types::ReplyKeyboardMarkup.new(
      keyboard: [MENU_BUTTONS.keys.map { |t| Telegram::Bot::Types::KeyboardButton.new(text: t) }],
      resize_keyboard: true,
      is_persistent: true
    )
  end
end
