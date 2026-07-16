class CreateThirdPartyApiLogs < ActiveRecord::Migration[8.0]
  def change
    create_table :third_party_api_logs, id: :uuid do |t|
      t.string :service, null: false
      t.string :http_method, null: false
      t.text :url, null: false
      t.jsonb :request_params, null: false, default: {}
      t.integer :response_status
      t.text :response_body
      t.text :error_message
      t.integer :duration_ms

      t.timestamps
    end

    add_index :third_party_api_logs, [ :service, :created_at ]
  end
end
