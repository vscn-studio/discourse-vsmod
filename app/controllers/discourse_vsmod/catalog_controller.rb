# frozen_string_literal: true

module ::DiscourseVsmod
  class CatalogController < ::ApplicationController
    requires_plugin PLUGIN_NAME
    skip_before_action :check_xhr, only: :index
    before_action :ensure_logged_in, only: :create_topic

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
      render json:
               Catalog.new.filters.merge(
                 "semantic_search_enabled" => SemanticCatalog.enabled?
               )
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
