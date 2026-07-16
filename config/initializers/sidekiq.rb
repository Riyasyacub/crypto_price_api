require "sidekiq"
require "sidekiq-cron"

redis_settings = { url: REDIS_URL }

Sidekiq.configure_client do |config|
  config.redis = redis_settings
end

Sidekiq.configure_server do |config|
  config.redis = redis_settings

  config.on(:startup) do
    Sidekiq::Cron::Job.load_from_hash!(YAML.load_file(Rails.root.join("config/schedule.yml")))
  end
end
