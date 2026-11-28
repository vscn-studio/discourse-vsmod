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
register_svg_icon "far-star"
register_svg_icon "star"
register_svg_icon "bell"
register_svg_icon "envelope"
register_svg_icon "download"

module ::DiscourseVsmod
  PLUGIN_NAME = "discourse-vsmod"
end

require_relative "lib/discourse_vsmod/engine"

after_initialize do
  reloadable_patch do
    SiteSetting.singleton_class.prepend(DiscourseVsmod::SiteSettingLabels)
  end

  UserUpdater::OPTION_ATTR.push(:vsmod_daily_email)
  add_to_serializer(:user_option, :vsmod_daily_email) do
    object.vsmod_daily_email
  end
  register_email_unsubscriber("vsmod_daily", DiscourseVsmod::EmailUnsubscriber)
  register_email_unsubscriber("vsmod_update", DiscourseVsmod::EmailUnsubscriber)

  add_to_serializer(
    :topic_view,
    :vsmod_subscription,
    include_condition: -> { SiteSetting.vsmod_enabled && scope.user.present? }
  ) do
    project = object.topic.vsmod_project
    if project
      {
        asset_id: project.asset_id,
        level:
          DiscourseVsmod::Subscription.find_by(
            user_id: scope.user.id,
            project_id: project.id
          )&.level || 0
      }
    end
  end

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
