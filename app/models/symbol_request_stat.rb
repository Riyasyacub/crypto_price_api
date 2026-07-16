class SymbolRequestStat < ApplicationRecord
  validates :symbol, presence: true
end
