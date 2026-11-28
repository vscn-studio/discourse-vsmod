# frozen_string_literal: true

require "ipaddr"
require "json"
require "net/http"
require "openssl"
require "resolv"
require "set"
require "uri"

module ::DiscourseVsmod
  class ModpackAutoSync
    MAX_BYTES = 5 * 1024 * 1024

    class Error < StandardError
    end

    def self.preview(url, versions)
      sync_settings = ModpackManifest.auto_sync(
        "enabled" => true,
        "url" => url
      )
      mods = filter_mods(fetch_mods(sync_settings.fetch("url")))
      raise Error if mods.empty?
      releases = versions.map { |version| { "modpackVersion" => version } }
      {
        "mods" => mods,
        "modpackVersion" => next_version(releases)
      }
    end

    def self.fetch_mods(url)
      uri = URI.parse(url)
      raise Error unless uri.is_a?(URI::HTTPS) && uri.host.present?
      address = Resolv.getaddresses(uri.host).find { |ip| public_ip?(ip) }
      raise Error unless address

      http = Net::HTTP.new(uri.host, uri.port)
      http.ipaddr = address
      http.use_ssl = true
      http.open_timeout = 5
      http.read_timeout = 20
      request = Net::HTTP::Get.new(uri.request_uri)
      request["Accept"] = "application/json"
      request["User-Agent"] = "Discourse-VSMod/0.1"
      body = +""
      http.request(request) do |http_response|
        raise Error unless http_response.is_a?(Net::HTTPSuccess)
        http_response.read_body do |chunk|
          body << chunk
          raise Error if body.bytesize > MAX_BYTES
        end
      end

      payload = JSON.parse(body)
      raise Error unless payload.is_a?(Hash) && payload["mods"].is_a?(Array)
      normalize_mods(payload["mods"])
    rescue URI::InvalidURIError,
           JSON::ParserError,
           Resolv::ResolvError,
           SocketError,
           SystemCallError,
           Timeout::Error,
           OpenSSL::SSL::SSLError
      raise Error
    end

    def self.normalize_mods(rows)
      raise Error unless rows.length.between?(1, 2000)
      ids = Set.new
      rows.map do |row|
        raise Error unless row.is_a?(Hash)
        id = row["modId"].to_s.strip
        version = row["version"].to_s.strip
        raise Error unless id.match?(/\A[a-zA-Z0-9_-]+\z/) && version.present?
        raise Error unless ids.add?(id.downcase)
        mod = { "modId" => id, "version" => version.first(100) }
        mod["name"] = row["name"].to_s.first(255) if row["name"].present?
        mod
      end
    end

    def self.public_ip?(value)
      ip = IPAddr.new(value)
      return false if ip.private? || ip.loopback? || ip.link_local?
      return false if ip.to_s == "::" || ip.to_s == "0.0.0.0"
      if ip.ipv4?
        blocked = %w[
          0.0.0.0/8
          100.64.0.0/10
          192.0.0.0/24
          192.0.2.0/24
          198.18.0.0/15
          198.51.100.0/24
          203.0.113.0/24
          224.0.0.0/4
        ]
        return false if blocked.any? { |range| IPAddr.new(range).include?(ip) }
      end
      return false if ip.ipv6? && !IPAddr.new("2000::/3").include?(ip)
      return false if ip.ipv6? && IPAddr.new("2001:db8::/32").include?(ip)
      true
    rescue IPAddr::InvalidAddressError
      false
    end

    def self.refresh(topic_id)
      field = TopicCustomField.find_by(topic_id: topic_id, name: Modpack::FIELD)
      topic = field && Topic.find_by(id: topic_id)
      return unless topic
      manifest = ModpackManifest.normalize(field.value)
      latest = manifest.fetch("releases").first
      settings = latest["autoSync"]
      return unless settings&.fetch("enabled", false)

      mods = filter_mods(fetch_mods(settings.fetch("url")))
      return if mods.empty? || same_mods?(latest.fetch("mods"), mods)

      topic.with_lock do
        current_field =
          TopicCustomField.find_by(topic_id: topic.id, name: Modpack::FIELD)
        current =
          current_field && ModpackManifest.normalize(current_field.value)
        current_latest = current&.fetch("releases")&.first
        next unless current_latest && current_latest["autoSync"] == settings
        next if same_mods?(current_latest.fetch("mods"), mods)

        release = current_latest.merge(
          "modpackVersion" => next_version(current.fetch("releases")),
          "mods" => mods
        )
        current["releases"] = [release, *current.fetch("releases")]
        current_field.update!(value: current.to_json)
        topic.update_columns(bumped_at: Time.zone.now)
      end
    rescue Error, ModpackManifest::Invalid => error
      Rails.logger.warn("VSMod modpack auto-sync failed for topic #{topic_id}: #{error.class}")
    end

    def self.filter_mods(mods)
      known = ModpackManifest.catalog_ids(Catalog.new)
      mods.select { |mod| known.include?(mod["modId"].downcase) }
    end

    def self.same_mods?(left, right)
      signature = lambda do |mods|
        mods.map { |mod| [mod["modId"].downcase, mod["version"]] }.sort
      end
      signature.call(left) == signature.call(right)
    end

    def self.next_version(releases, date: Time.zone.today)
      prefix = format("%04d.%02d%02d.", date.year, date.month, date.day)
      sequence = releases.filter_map do |release|
        version = release["modpackVersion"].to_s
        match = /\A#{Regexp.escape(prefix)}(\d+)\z/.match(version)
        match[1].to_i if match
      end.max.to_i + 1
      "#{prefix}#{sequence}"
    end
  end
end
