# frozen_string_literal: true

module ::DiscourseVsmod
  class Engine < ::Rails::Engine
    engine_name PLUGIN_NAME
    isolate_namespace DiscourseVsmod
    # Controllers need these services during eager loading, before after_initialize.
    config.autoload_paths << File.join(config.root, "lib")
  end
end
