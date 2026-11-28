# frozen_string_literal: true

require "json"
require "uri"

module ::DiscourseVsmod
  class ModpackManifest
    MAX_BYTES = 1_048_576
    LOCALIZED_FIELDS = %w[modpackName modpackSummary modpackDescription].freeze

    class Invalid < StandardError
    end

    def self.normalize(input)
      raise Invalid if input.is_a?(String) && input.bytesize > MAX_BYTES
      data = input.is_a?(String) ? JSON.parse(input) : input
      unless data.is_a?(Hash) && data.to_json.bytesize <= MAX_BYTES
        raise Invalid
      end

      result = {
        "modpackName" => text(data["modpackName"], 255, required: true),
        "gameVersion" => text(data["gameVersion"], 80, required: true),
        "modpackVersion" => text(data["modpackVersion"], 80, required: true),
        "modpackAuthors" => strings(data["modpackAuthors"], 30, 100),
        "modpackTags" => strings(data["modpackTags"], 30, 100),
        "modpackSummary" => text(data["modpackSummary"], 1000),
        "modpackDescription" => text(data["modpackDescription"], 100_000),
        "modpackWebsite" => text(data["modpackWebsite"], 2000)
      }
      website = result["modpackWebsite"]
      unless website.empty?
        uri = URI.parse(website)
        unless %w[https http].include?(uri.scheme) && uri.host.present? &&
                 uri.userinfo.nil?
          raise Invalid
        end
      end

      mods = data["mods"]
      raise Invalid unless mods.is_a?(Array) && mods.length.between?(1, 2000)
      ids = Set.new
      result["mods"] = mods.map do |mod|
        raise Invalid unless mod.is_a?(Hash)
        id = text(mod["modId"], 100, required: true)
        unless id.match?(/\A[a-zA-Z0-9_-]+\z/) && ids.add?(id.downcase)
          raise Invalid
        end
        entry = {
          "modId" => id,
          "version" => text(mod["version"], 100, required: true)
        }
        entry["name"] = text(mod["name"], 255) if mod["name"].present?
        entry
      end

      data.each do |key, value|
        unless key.match?(
                 /\A(?:#{LOCALIZED_FIELDS.join("|")})\[[a-zA-Z0-9_-]{2,35}\]\z/
               )
          next
        end
        result[key] = text(
          value,
          key.start_with?("modpackDescription[") ? 100_000 : 1000
        )
      end
      raise Invalid if result.to_json.bytesize > MAX_BYTES
      result
    rescue JSON::ParserError, URI::InvalidURIError, ArgumentError
      raise Invalid
    end

    def self.text(value, limit, required: false)
      raise Invalid unless value.nil? || value.is_a?(String)
      value = value.to_s.strip
      if value.length > limit || value.include?("\u0000") ||
           (required && value.empty?)
        raise Invalid
      end
      value
    end

    def self.strings(value, count, length)
      value ||= []
      raise Invalid unless value.is_a?(Array) && value.length <= count
      value.map { |entry| text(entry, length, required: true) }.uniq
    end
  end
end
