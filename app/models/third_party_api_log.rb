class ThirdPartyApiLog < ApplicationRecord
  validates :service, :http_method, :url, presence: true
end
