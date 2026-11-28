# frozen_string_literal: true

require "digest"

module ::DiscourseVsmod
  class Cache
    def self.fetch(key, ttl:, stale: true)
      cache_key = "vsmod:#{Digest::SHA256.hexdigest(key)}"
      cached = Discourse.cache.read(cache_key)
      return cached if cached

      DistributedMutex.synchronize("#{cache_key}:lock") do
        cached = Discourse.cache.read(cache_key)
        return cached if cached
        begin
          result = {
            "data" => yield,
            "fetched_at" => Time.now.utc.iso8601,
            "stale" => false
          }
          Discourse.cache.write(cache_key, result, expires_in: ttl)
          Discourse.cache.write(
            "#{cache_key}:stale",
            result,
            expires_in: 24.hours
          )
          result
        rescue Api::Error
          fallback = stale && Discourse.cache.read("#{cache_key}:stale")
          raise unless fallback
          fallback.merge("stale" => true)
        end
      end
    end
  end
end
