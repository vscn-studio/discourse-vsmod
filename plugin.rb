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
register_svg_icon "file-import"

module ::DiscourseVsmod
  PLUGIN_NAME = "discourse-vsmod"
end

require_relative "lib/discourse_vsmod/engine"

after_initialize do
  register_topic_custom_field_type(
    "vsmod_modpack",
    :json,
    max_length: 1_048_576
  )
  register_topic_custom_field_type("vsmod_modpack_downloads", :json)
  add_permitted_post_create_param(:vsmod_manifest)
  allow_new_queued_post_payload_attribute(:vsmod_manifest)
  add_permitted_post_update_param(:vsmod_manifest) do |post, value|
    if value.present? &&
         (
           !post.is_first_post? ||
             !post.topic.custom_fields[DiscourseVsmod::Modpack::FIELD]
         )
      raise Discourse::InvalidParameters.new(:vsmod_manifest)
    end
  end

  reloadable_patch { PostRevisor.prepend(DiscourseVsmod::ModpackPostRevisor) }
  reloadable_patch do
    TopicCustomField.has_many :vsmod_upload_references,
                              as: :target,
                              class_name: "UploadReference",
                              dependent: :destroy
    Topic.prepend(DiscourseVsmod::ModpackUploadReferences)
  end
  on(:before_create_post) do |_post, opts|
    next if opts[:vsmod_manifest].blank?
    if !SiteSetting.vsmod_enabled || opts[:topic_id].present? ||
         opts[:archetype].to_s == Archetype.private_message
      raise Discourse::InvalidParameters.new(:vsmod_manifest)
    end
  end

  on(:before_create_topic) do |topic, creator|
    # Catalog imports are requested by individually rate-limited users but share one author.
    if creator.opts[:vsmod_catalog_import] == true
      topic.define_singleton_method(:limit_topics_per_day) { nil }
    end
  end

  # Queued topics validate through TopicCreator and skip validation on approval.
  %i[after_validate_topic before_create_topic].each do |event|
    on(event) do |topic, creator|
      next if creator.opts[:vsmod_manifest].blank?
      if !SiteSetting.vsmod_enabled || topic.private_message?
        raise Discourse::InvalidParameters.new(:vsmod_manifest)
      end
      manifest = DiscourseVsmod::Modpack.parse(creator.opts[:vsmod_manifest])
      DiscourseVsmod::ModpackResources.validate!(manifest, creator.user)
      topic.custom_fields[DiscourseVsmod::Modpack::FIELD] = manifest
    end
  end

  PostRevisor.track_topic_field(:vsmod_manifest) do |changes, value|
    next if value.blank?
    topic = changes.topic
    previous = topic.custom_fields[DiscourseVsmod::Modpack::FIELD]
    unless previous && SiteSetting.vsmod_enabled
      raise Discourse::InvalidParameters.new(:vsmod_manifest)
    end
    manifest = DiscourseVsmod::Modpack.parse(value)
    DiscourseVsmod::ModpackResources.validate!(
      manifest,
      changes.user,
      previous: previous
    )
    changes.record_change("vsmod_manifest", previous.to_json, manifest.to_json)
    topic.custom_fields[DiscourseVsmod::Modpack::FIELD] = manifest
  end

  add_to_serializer(
    :post,
    :vsmod_modpack,
    include_condition: -> do
      SiteSetting.vsmod_enabled && object.is_first_post? && !object.hidden? &&
        !object.trashed? && scope.can_see?(object.topic)
    end
  ) do
    manifest = DiscourseVsmod::Modpack.manifest(object.topic)
    if manifest
      manifest["releases"].each do |release|
        release["iconUrl"] = DiscourseVsmod::ModpackResources.url(
          object.topic,
          release["iconUploadId"]
        ) if release["iconUploadId"]
      end
    end
    manifest
  end

  add_to_serializer(
    :post,
    :vsmod_modpack_stats,
    include_condition: -> do
      SiteSetting.vsmod_enabled && object.is_first_post? && !object.hidden? &&
        !object.trashed? && scope.can_see?(object.topic) &&
        object.topic.custom_fields[DiscourseVsmod::Modpack::FIELD].present?
    end
  ) { DiscourseVsmod::Modpack.stats(object.topic) }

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
        "translation" =>
          DiscourseVsmod::ContentTranslation.new(project, scope).for_display,
        "tag_labels" =>
          DiscourseVsmod::AiMetadata.tag_labels(
            Array(project.snapshot["tags"]),
            DiscourseVsmod::AiMetadata.locale_for(scope.user)
          ),
        "source_available" => project.source_available,
        "synced_at" => project.synced_at&.iso8601
      )
    end
  end
end
