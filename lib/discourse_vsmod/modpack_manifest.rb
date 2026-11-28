# frozen_string_literal: true

require "json"

module ::DiscourseVsmod
  class ModpackManifest
    MAX_BYTES = 1_048_576

    class Invalid < StandardError
    end

    def self.data(input)
      raise Invalid if input.is_a?(String) && input.bytesize > MAX_BYTES
      data = input.is_a?(String) ? JSON.parse(input) : input
      unless data.is_a?(Hash) && data.to_json.bytesize <= MAX_BYTES
        raise Invalid
      end

      data
    rescue JSON::ParserError, ArgumentError
      raise Invalid
    end

    def self.normalize(input)
      input = data(input)
      releases = input.key?("releases") ? input["releases"] : [input]
      raise Invalid unless releases.is_a?(Array) && releases.any?
      versions = Set.new
      {
        "releases" =>
          releases.map do |release|
            raise Invalid unless release.is_a?(Hash)
            version = text(release["modpackVersion"], 80, required: true)
            raise Invalid unless versions.add?(version)
            {
              "gameVersion" => text(release["gameVersion"], 80, required: true),
              "modpackVersion" => version,
              "mods" => mods(release)
            }
          end
      }
    end

    def self.mods(input)
      mods = data(input)["mods"]
      raise Invalid unless mods.is_a?(Array) && mods.length.between?(1, 2000)
      ids = Set.new
      mods.map do |mod|
        raise Invalid unless mod.is_a?(Hash)
        id = text(mod["modId"], 100, required: true)
        unless id.match?(/\A[a-zA-Z0-9_-]+\z/) && ids.add?(id.downcase)
          raise Invalid
        end
        {
          "modId" => id,
          "version" => text(mod["version"], 100, required: true)
        }
      end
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
  end
end
