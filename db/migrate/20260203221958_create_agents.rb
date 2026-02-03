class CreateAgents < ActiveRecord::Migration[8.1]
  def change
    create_table :agents do |t|
      t.string :telegram_id
      t.string :name
      t.string :locale, default: "fr"

      t.timestamps
    end
    add_index :agents, :telegram_id, unique: true
  end
end
