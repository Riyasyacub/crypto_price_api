class Price < ApplicationRecord
  validates :symbol, :fetched_at, presence: true
  validates :price_usd, presence: true, numericality: { greater_than: 0 }

  def self.latest_for(symbol)
    where(symbol: symbol).order(fetched_at: :desc).first
  end
end
