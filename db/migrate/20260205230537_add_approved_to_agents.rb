class AddApprovedToAgents < ActiveRecord::Migration[8.1]
  def up
    add_column :agents, :approved, :boolean, default: false, null: false
    Agent.update_all(approved: true)
  end

  def down
    remove_column :agents, :approved
  end
end
