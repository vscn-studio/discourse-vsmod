# frozen_string_literal: true

# Services can also be exercised without booting Rails. Full integration specs always
# require rails_helper and must run inside a Discourse test installation.
if ENV["VSMOD_STANDALONE"] == "1"
  require "active_support"
  require "active_support/core_ext"
  require "active_support/cache"
  require "i18n"
  require "nokogiri"
  require "webmock/rspec"

  module DiscourseVsmod
  end

  module Discourse
    class NotFound < StandardError
    end

    def self.cache
      @cache ||= ActiveSupport::Cache::MemoryStore.new
    end
  end

  module DistributedMutex
    def self.synchronize(_key)
      yield
    end
  end

  module SiteSetting
    def self.default_locale
      "en"
    end

    def self.vsmod_catalog_cache_minutes
      10
    end

    def self.vsmod_download_cdn_host
      ""
    end

    def self.max_post_length
      32_000
    end

    def self.max_topic_title_length
      255
    end

    def self.allowed_href_schemes
      "http|https"
    end
  end

  # Content tests below cover conversion and the snapshot contract. Cooking/XSS
  # assertions run separately against real PrettyText in content_integration_spec.
  module PrettyText
    def self.cook(markdown, _options)
      markdown
    end
  end

  reference = ENV.fetch("DISCOURSE_REFERENCE")
  require File.join(reference, "lib/html_to_markdown")
  %w[api cache catalog catalog_category content].each do |name|
    require_relative "../lib/discourse_vsmod/#{name}"
  end
  I18n.load_path +=
    Dir[File.expand_path("../config/locales/server.*.yml", __dir__)]
  WebMock.disable_net_connect!
else
  require "rails_helper"
end

def vsmod_fixture
  JSON.parse(File.read(File.join(__dir__, "fixtures/project.json")))
end

RSpec.configure do |config|
  config.before(:each, vsmod_unit: true) { Discourse.cache.clear }
end
