# frozen_string_literal: true

module ::DiscourseVsmod
  class CatalogController < ::ApplicationController
    requires_plugin PLUGIN_NAME
    skip_before_action :check_xhr, only: %i[index tag]
    before_action :ensure_logged_in, only: %i[create_topic translate]

    rescue_from ::DiscourseVsmod::Api::Error do
      render json: {
               errors: [I18n.t("vsmod.api_error")]
             },
             status: :service_unavailable
    end

    rescue_from ::DiscourseVsmod::Importer::ConfigurationError do |error|
      render json: { errors: [error.message] }, status: :unprocessable_entity
    end

    def index
      render "default/empty"
    end

    def mods
      RateLimiter.new(
        current_user,
        "vsmod-catalog:#{request.remote_ip}",
        60,
        1.minute
      ).performed!
      result = Catalog.new.list(params)
      result[:items], result[:translation_pending] = cards(result[:items])
      render json: result
    end

    def filters
      filters = Catalog.new.filters
      tags = filters.fetch("tags")
      labels =
        AiMetadata.tag_labels(
          tags.pluck("name"),
          AiMetadata.locale_for(current_user)
        )
      render json:
               filters.merge(
                 "tags" =>
                   tags.map do |tag|
                     tag.merge("translated_name" => labels[tag["name"]])
                   end,
                 "semantic_search_enabled" => SemanticCatalog.enabled?
               )
    end

    def tag
      name = params.require(:name).to_s
      tag =
        Catalog
          .new
          .filters
          .fetch("tags")
          .find { |item| item["name"].casecmp?(name) }
      raise Discourse::NotFound unless tag
      query = { tags: tag.fetch("tagid") }
      if CatalogCategory.server_tweak_ids.include?(params[:asset_id].to_i)
        query[:category] = "server_tweaks"
      end
      redirect_to "#{Discourse.base_path}/moddb?#{query.to_query}"
    end

    def search_results
      RateLimiter.new(
        current_user,
        "vsmod-semantic:#{request.remote_ip}",
        10,
        1.minute
      ).performed!
      unless current_user
        RateLimiter.new(
          nil,
          "semantic-search-anon-global",
          60,
          1.minute
        ).performed!
      end
      result = SemanticCatalog.search(params[:q], category: params[:category])
      result[:items], result[:translation_pending] =
        cards(result[:items], exclude_unavailable: true)
      render json: result
    end

    def authors
      RateLimiter.new(
        current_user,
        "vsmod-authors:#{request.remote_ip}",
        30,
        1.minute
      ).performed!
      render json: { authors: Catalog.new.authors(params[:name]) }
    end

    def create_topic
      result = Importer.new(current_user).open(params[:asset_id].to_i)
      render json: result, status: result[:created] ? :created : :ok
    end

    def translate
      project = Project.find_by!(asset_id: params[:asset_id])
      topic = project.topic
      post = topic&.first_post
      unless topic&.visible? && post && !post.hidden? && !post.trashed? &&
               guardian.can_see?(post)
        raise Discourse::NotFound
      end
      translator = ContentTranslation.new(project, guardian)
      raise Discourse::InvalidAccess unless translator.can_request?
      part = params.require(:part).to_s
      digest = params.require(:digest).to_s
      RateLimiter.new(
        current_user,
        "vsmod-content-translation",
        6,
        5.minutes
      ).performed!
      hijack do
        render json: { cooked: translator.translate(part, digest) }
      rescue Discourse::NotFound
        render json: failed_json, status: :not_found
      rescue ContentTranslation::Unavailable
        render json: {
                 errors: [I18n.t("vsmod.content_translation_failed")]
               },
               status: :service_unavailable
      end
    end

    private

    def cards(items, exclude_unavailable: false)
      pending = false
      locale = AiMetadata.locale_for(current_user)
      translations = AiMetadata.lookup(items, locale)
      projects =
        Project
          .where(asset_id: items.map { |item| item["assetid"] })
          .includes(topic: :first_post)
          .index_by(&:asset_id)
      rows =
        items.filter_map do |item|
          project = projects[item["assetid"].to_i]
          topic = project&.topic
          post = topic&.first_post
          visible =
            topic && post && !post.hidden? && !post.trashed? &&
              topic.visible? && guardian.can_see?(topic)
          next if exclude_unavailable && project && !visible
          translated, missing = AiMetadata.cached(item, translations)
          AiMetadata.enqueue(item, locale) if missing
          pending ||= missing
          translated.merge(
            "source_tags" => Array(item["tags"]),
            "logo" => Content.safe_url(item["logo"]),
            "topic_url" => visible ? topic.relative_url : nil,
            "topic_unavailable" => project.present? && !visible,
            "local_replies" => visible ? [topic.posts_count - 1, 0].max : nil
          )
        end
      [rows, pending]
    end
  end
end
