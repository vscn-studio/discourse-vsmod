# frozen_string_literal: true

require "net/http"
require "json"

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
      body = +""
      Net::HTTP.start(
        uri.host,
        uri.port,
        use_ssl: true,
        open_timeout: 5,
        read_timeout: 20
      ) do |http|
        request = Net::HTTP::Get.new(uri)
        request["Accept"] = "application/json"
        request["User-Agent"] = "Discourse-VSMod/0.1"
        http.request(request) do |response|
          if response.code.to_i == 404
            raise NotFound, "Official project not found"
          end
          unless response.is_a?(Net::HTTPSuccess)
            raise Error, "ModDB HTTP #{response.code}"
          end
          response.read_body do |chunk|
            body << chunk
            raise Error, "ModDB response too large" if body.bytesize > MAX_BYTES
          end
        end
      end
      data = JSON.parse(body)
      raise Error, "Invalid ModDB response" unless data.is_a?(Hash)
      status = data["statuscode"].to_i
      raise NotFound, "Official project not found" if status == 404
      raise Error, "ModDB API #{status}" unless status == 200
      data
    rescue JSON::ParserError,
           IOError,
           SystemCallError,
           Timeout::Error,
           OpenSSL::SSL::SSLError => e
      raise Error, "ModDB request failed: #{e.class}"
    end

    def detail(api_mod_id)
      data = get("mod/#{Integer(api_mod_id)}")["mod"]
      unless data.is_a?(Hash) && data["assetid"].to_i.positive? &&
               data["modid"].to_i == Integer(api_mod_id)
        raise Error, "Invalid project detail"
      end
      data
    end
  end
end
