# frozen_string_literal: true

require "json"
require "uri"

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
            normalized = {
              "gameVersion" => text(release["gameVersion"], 80, required: true),
              "modpackVersion" => version,
              "mods" => mods(release)
            }.merge(resources(release))
            if release.key?("modpackSummary")
              normalized["modpackSummary"] = text(release["modpackSummary"], 1000)
            end
            normalized["autoSync"] = auto_sync(release["autoSync"]) if
              release.key?("autoSync")
            normalized
          end
      }
    end

    def self.import(input, catalog: Catalog.new)
      input = data(input)
      imported_mods = mods(input)
      known_ids = catalog_ids(catalog)
      result =
        {
          "mods" =>
            imported_mods.select do |mod|
              known_ids.include?(mod["modId"].downcase)
            end
        }.merge(resources(input, allow_relative: true))
      removed_mods = imported_mods.filter_map do |mod|
        mod["modId"] unless known_ids.include?(mod["modId"].downcase)
      end
      result["removedMods"] = removed_mods if removed_mods.present?
      %w[gameVersion modpackVersion].each do |key|
        result[key] = text(input[key], 80, required: true) unless input[key].nil?
      end
      if input.key?("modpackSummary")
        result["modpackSummary"] = text(input["modpackSummary"], 1000)
      end
      result
    end

    def self.catalog_ids(catalog)
      catalog
        .all_projects
        .flat_map { |project| Array(project["modidstrs"]) }
        .map { |id| id.to_s.downcase }
        .to_set
    end

    def self.auto_sync(value)
      raise Invalid unless value.is_a?(Hash)
      enabled = value["enabled"]
      raise Invalid unless [true, false].include?(enabled)
      url = text(value["url"], 2000)
      if enabled
        uri = URI.parse(url)
        unless uri.scheme == "https" && uri.host.present? && uri.userinfo.nil?
          raise Invalid
        end
      end
      { "enabled" => enabled, "url" => url }
    rescue URI::InvalidURIError
      raise Invalid
    end

    def self.resources(input, allow_relative: false)
      result = {}
      if input["iconUploadId"]
        result["iconUploadId"] = upload_id(input["iconUploadId"])
      elsif input["modpackIcon"].present?
        result["modpackIcon"] = resource_url(
          input["modpackIcon"],
          allow_relative: allow_relative
        )
      end
      if input.key?("modConfigs")
        files = input["modConfigs"]
        raise Invalid unless files.is_a?(Array) && files.length <= 200
        paths = Set.new
        result["modConfigs"] = files.map do |file|
          raise Invalid unless file.is_a?(Hash)
          path = config_path(file["path"])
          raise Invalid unless paths.add?(path.downcase)
          resource =
            if file["uploadId"]
              { "uploadId" => upload_id(file["uploadId"]) }
            else
              {
                "url" =>
                  resource_url(file["url"], allow_relative: allow_relative)
              }
            end
          { "path" => path }.merge(resource)
        end
      end
      result
    end

    def self.upload_id(value)
      raise Invalid unless value.is_a?(Integer) && value.positive?
      value
    end

    def self.config_path(value)
      path = text(value, 500, required: true).tr("\\", "/")
      if path
           .split("/", -1)
           .any? { |part|
             part.empty? || %w[. ..].include?(part) ||
               part.match?(/[<>:"|?*\x00-\x1f]/)
           }
        raise Invalid
      end
      path
    end

    def self.resource_url(value, allow_relative: false)
      value = text(value, 2000, required: true)
      if allow_relative && !value.match?(/\A[a-z][a-z0-9+.-]*:/i) &&
           !value.start_with?("//")
        return config_path(value.delete_prefix("./"))
      end
      if allow_relative && value.match?(%r{\A(file:///|[a-z]:[\\/])}i)
        # A browser import needs a second file selection for local resources.
        value = URI::DEFAULT_PARSER.unescape(value) if value.match?(/\Afile:/i)
        return config_path(value.tr("\\", "/").split("/").last)
      end
      uri = URI.parse(value)
      if %w[http https].include?(uri.scheme) && uri.host.present? &&
           uri.userinfo.nil?
        return value
      end
      raise Invalid
    rescue URI::InvalidURIError
      raise Invalid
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
        result = {
          "modId" => id,
          "version" => text(mod["version"], 100, required: true)
        }
        result["name"] = text(mod["name"], 255) if mod["name"].present?
        result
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
