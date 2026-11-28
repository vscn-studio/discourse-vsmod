# frozen_string_literal: true

# name: discourse-vsmod
# about: VintageStory ModDB for Discourse. Browse official mods and discuss them in native topics.
# version: 0.1.0
# authors: HansJack
# url: https://github.com/vscn-studio/discourse-vsmod
# required_version: 2026.5.0

enabled_site_setting :vsmod_enabled
register_asset "stylesheets/vsmod.scss"
register_svg_icon "cubes"

module ::DiscourseVsmod
  PLUGIN_NAME = "discourse-vsmod"
end

require_relative "lib/discourse_vsmod/engine"

after_initialize do
  register_search_advanced_filter(/\Ain:vsmod\z/) do |posts|
    posts.where(topic_id: DiscourseVsmod::Project.select(:topic_id))
  end

  add_to_class(:topic, :vsmod_project) do
    @vsmod_project ||= DiscourseVsmod::Project.find_by(topic_id: id)
  end

  add_to_serializer(
    :post,
    :vsmod,
    include_condition: -> do
      SiteSetting.vsmod_enabled && object.post_number == 1 && !object.hidden? &&
        !object.trashed? && scope.can_see?(object.topic)
    end
  ) do
    project = object.topic.vsmod_project
    if project
      DiscourseVsmod::Content.for_display(project.snapshot).merge(
        "source_available" => project.source_available,
        "synced_at" => project.synced_at&.iso8601
      )
    end
  end
end
