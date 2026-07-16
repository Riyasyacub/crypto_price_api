class CreateSymbolRequestStats < ActiveRecord::Migration[8.0]
  def change
    create_table :symbol_request_stats, id: :uuid do |t|
      t.string :symbol, null: false
      t.bigint :count, null: false, default: 0

      t.timestamps
    end

    add_index :symbol_request_stats, :symbol, unique: true
    add_index :symbol_request_stats, :count, order: :desc
  end
end
