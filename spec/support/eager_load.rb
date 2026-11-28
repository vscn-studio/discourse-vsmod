# frozen_string_literal: true

require "rails"
require "action_controller/railtie"
require "tmpdir"

plugin_root = File.expand_path("../..", __dir__)

# Exercise the real Rails engine, loader, and controller in a fresh process.
# Only the surrounding Discourse APIs are replaced; no database is needed.
class ApplicationController < ActionController::Base
  before_action :check_xhr

  def self.requires_plugin(*)
  end
end

# Discourse has its own top-level Api namespace, distinct from the plugin API.
module Api
end

class UserNotifications
  def self.helper(*)
  end
end

module UserNotificationsHelper
end

module EmailControllerHelper
  class BaseEmailUnsubscriber
  end
end

module DiscourseVsmod
  PLUGIN_NAME = "discourse-vsmod"
end

require File.join(plugin_root, "lib/discourse_vsmod/engine")

module Discourse
  class Application < Rails::Application
    config.eager_load = true
    config.secret_key_base = "vsmod-boot-check"
    config.logger = Logger.new(File::NULL)
  end
end

Dir.mktmpdir("vsmod-boot-") do |app_root|
  app = Discourse::Application.instance
  app.config.root = app_root
  # Models and jobs require the full Discourse database/worker environment.
  Rails.autoloaders.main.ignore(File.join(plugin_root, "app/models"))
  Rails.autoloaders.main.ignore(File.join(plugin_root, "app/jobs"))

  app.config.after_initialize do
    controller = DiscourseVsmod::CatalogController
    errors = controller.rescue_handlers.map(&:first)
    if errors.exclude?(DiscourseVsmod::Api::Error.name) ||
         errors.exclude?(DiscourseVsmod::Importer::ConfigurationError.name)
      raise "Plugin exception handlers were not registered during eager loading"
    end
    puts "Rails eager loading completed before plugin after_initialize"
  end

  app.initialize!
end
