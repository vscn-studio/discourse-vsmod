# frozen_string_literal: true

require "net/http"
require "json"
require "nokogiri"

module ::DiscourseVsmod
  class Api
    BASE_URL = "https://mods.vintagestory.at/api"
    MAX_BYTES = 25 * 1024 * 1024

    class Error < StandardError
    end

    class NotFound < Error
    end

    def get(path, params = {})
      uri = URI("#{BASE_URL}/#{path}")
      uri.query =
        URI.encode_www_form(
          params.to_a.flat_map do |key, value|
            Array(value).map { |v| [key, v] }
          end
        ) if params.present?
      body, = request(uri)
      data = JSON.parse(body)
      raise Error, "Invalid ModDB response" unless data.is_a?(Hash)
      status = data["statuscode"].to_i
      raise NotFound, "Official project not found" if status == 404
      raise Error, "ModDB API #{status}" unless status == 200
      data
    rescue JSON::ParserError
      raise Error, "Invalid ModDB JSON"
    end

    # The legacy JSON API maps both categories to "mod". The public list
    # supplies the official classification, with page IDs or URL aliases.
    def server_tweak_paths
      paths = Set.new
      cursors = Set.new
      params = [%w[paging 1], %w[c s]]
      loop do
        uri = URI("https://mods.vintagestory.at/list/mod")
        uri.query = URI.encode_www_form(params)
        body, cursor = request(uri, accept: "text/html")
        cards = Nokogiri::HTML5.fragment(body).css(".mod")
        if cards.empty? && body.strip.present?
          raise Error, "Invalid ModDB server tweak list"
        end
        cards.each do |card|
          path = card.at_css("a[href]")&.[]("href")
          unless path&.match?(%r{\A/(?:show/mod/\d+|[^/?#]+)\z})
            raise Error, "Invalid ModDB project path"
          end
          paths.add(URI::DEFAULT_PARSER.unescape(path))
        end
        break if cursor.blank?
        raise Error, "Repeated ModDB cursor" unless cursors.add?(cursor)
        pairs = URI.decode_www_form(cursor.delete_prefix("&"))
        unless pairs.size == 3 && pairs.all? { |name, _| name == "cursor[]" }
          raise Error, "Invalid ModDB cursor"
        end
        params = [%w[paging 1], %w[c s]] + pairs
      end
      paths.to_a
    rescue ArgumentError => error
      raise Error, "Invalid ModDB pagination: #{error.class}"
    end

    def detail(api_mod_id)
      data = get("mod/#{Integer(api_mod_id)}")["mod"]
      unless data.is_a?(Hash) && data["assetid"].to_i.positive? &&
               data["modid"].to_i == Integer(api_mod_id)
        raise Error, "Invalid project detail"
      end
      data
    end

    private

    def request(uri, accept: "application/json")
      body = +""
      cursor = nil
      Net::HTTP.start(
        uri.host,
        uri.port,
        use_ssl: true,
        open_timeout: 5,
        read_timeout: 20
      ) do |http|
        request = Net::HTTP::Get.new(uri)
        request["Accept"] = accept
        request["User-Agent"] = "Discourse-VSMod/0.1"
        http.request(request) do |response|
          if response.code.to_i == 404
            raise NotFound, "Official project not found"
          end
          unless response.is_a?(Net::HTTPSuccess)
            raise Error, "ModDB HTTP #{response.code}"
          end
          cursor = response["X-Fetch-Cursor"]
          response.read_body do |chunk|
            body << chunk
            raise Error, "ModDB response too large" if body.bytesize > MAX_BYTES
          end
        end
      end
      [body, cursor]
    rescue IOError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError => e
      raise Error, "ModDB request failed: #{e.class}"
    end
  end
end
