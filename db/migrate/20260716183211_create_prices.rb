class CreatePrices < ActiveRecord::Migration[8.0]
  def change
    enable_extension "pgcrypto"

    create_table :prices, id: :uuid do |t|
      t.string :symbol, null: false
      t.decimal :price_usd, null: false, precision: 20, scale: 8
      t.datetime :fetched_at, null: false

      t.timestamps
    end

    add_index :prices, [ :symbol, :fetched_at ], order: { fetched_at: :desc }
  end
end
