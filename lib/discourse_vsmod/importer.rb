# frozen_string_literal: true

module ::DiscourseVsmod
  class Importer
    class ConfigurationError < StandardError
    end

    def self.bot
      name = SiteSetting.vsmod_bot_username.to_s.strip
      user =
        (
          if name == "system"
            Discourse.system_user
          else
            User.find_by(username_lower: name.downcase)
          end
        )
      if !user || !user.active? || user.suspended? || user.silenced?
        raise ConfigurationError, I18n.t("vsmod.invalid_bot")
      end
      user
    end

    def initialize(user, api: Api.new, catalog: nil)
      @user = user
      @guardian = Guardian.new(user)
      @api = api
      @catalog = catalog || Catalog.new(api: api)
    end

    def open(asset_id)
      raise Discourse::InvalidAccess unless @user
      existing = Project.find_by(asset_id: asset_id)
      return topic_result(existing, created: false) if existing

      category = Category.find_by(id: SiteSetting.vsmod_category_id)
      raise ConfigurationError, I18n.t("vsmod.invalid_category") if !category
      if @user.suspended? || @user.silenced? || !@user.active? || @user.staged?
        raise Discourse::InvalidAccess
      end
      unless @guardian.can_see_category?(category) &&
               @guardian.can_post_in_category?(category) &&
               @guardian.can_create_post?(nil)
        raise Discourse::InvalidAccess
      end
      author = self.class.bot
      unless author.guardian.can_create_topic_on_category?(category)
        raise ConfigurationError, I18n.t("vsmod.bot_cannot_post")
      end

      RateLimiter.new(@user, "vsmod-create", 5, 1.minute).performed!
      item = @catalog.find_asset(asset_id)
      detail = @api.detail(item.fetch("modid"))
      unless detail["assetid"].to_i == asset_id
        raise Api::Error, "Project page mismatch"
      end
      content = Content.new(detail)

      DistributedMutex.synchronize("vsmod:project:#{asset_id}") do
        existing = Project.find_by(asset_id: asset_id)
        return topic_result(existing, created: false) if existing
        creator = nil
        project =
          Project.transaction do
            creator =
              PostCreator.new(
                author,
                title: content.title,
                raw: content.raw,
                category: category.id,
                vsmod_catalog_import: true,
                skip_jobs: true,
                auto_track: false
              )
            post = creator.create!
            Project.create!(
              asset_id: asset_id,
              api_mod_id: detail.fetch("modid"),
              topic_id: post.topic_id,
              snapshot: content.snapshot,
              content_digest: content.digest,
              synced_at: Time.now.utc,
              next_sync_at: Project.next_sync
            )
          end
        creator.enqueue_jobs
        topic_result(project, created: true)
      end
    end

    private

    def topic_result(project, created:)
      topic = Topic.find_by(id: project.topic_id)
      first_post = topic&.first_post
      if !topic || !first_post || first_post.hidden? || first_post.trashed? ||
           !topic.visible? || !@guardian.can_see?(topic)
        raise Discourse::NotFound
      end
      { topic_id: topic.id, topic_url: topic.relative_url, created: created }
    end
  end
end
