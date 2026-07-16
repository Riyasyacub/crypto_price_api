FactoryBot.define do
  factory :price do
    symbol { "btc" }
    price_usd { BigDecimal("67123.45") }
    fetched_at { Time.current }
  end
end
