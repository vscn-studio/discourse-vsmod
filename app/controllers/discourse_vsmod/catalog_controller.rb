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
      projects =
        Project
          .where(asset_id: result[:items].map { |item| item["assetid"] })
          .includes(topic: :first_post)
          .index_by(&:asset_id)
      result[:items] = result[:items].map do |item|
        project = projects[item["assetid"].to_i]
        topic = project&.topic
        post = topic&.first_post
        visible =
          topic && post && !post.hidden? && !post.trashed? && topic.visible? &&
            guardian.can_see?(topic)
        item.merge(
          "logo" => Content.safe_url(item["logo"]),
          "topic_url" => visible ? topic.relative_url : nil,
          "topic_unavailable" => project.present? && !visible,
          "local_replies" => visible ? [topic.posts_count - 1, 0].max : nil
        )
      end
      render json: result
    end

    def filters
      render json:
               Catalog.new.filters.merge(
                 "semantic_search_enabled" => semantic_search_enabled?
               )
    end

    def search_results
      raise Discourse::InvalidAccess unless semantic_search_enabled?
      ids =
        Array(params[:topic_ids]).take(100).map(&:to_i).select(&:positive?).uniq
      projects =
        Project
          .where(topic_id: ids)
          .includes(topic: :first_post)
          .index_by(&:topic_id)
      items =
        ids.filter_map do |id|
          project = projects[id]
          topic = project&.topic
          post = topic&.first_post
          unless topic && post && !post.hidden? && !post.trashed? &&
                   topic.visible? && guardian.can_see?(topic)
            next
          end
          snapshot = project.snapshot
          {
            "assetid" => project.asset_id,
            "name" => snapshot["name"],
            "author" => snapshot["author"],
            "logo" => Content.safe_url(snapshot["logo"]),
            "summary" =>
              Nokogiri::HTML5
                .fragment(snapshot["description_cooked"].to_s)
                .text
                .truncate(240),
            "tags" => snapshot["tags"],
            "downloads" => snapshot["downloads"],
            "comments" => snapshot["comments"],
            "topic_url" => topic.relative_url,
            "local_replies" => [topic.posts_count - 1, 0].max
          }
        end
      render json: { items: items }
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

    def semantic_search_enabled?
      defined?(::DiscourseAi::Embeddings::SemanticSearch) &&
        SiteSetting.discourse_ai_enabled &&
        SiteSetting.ai_embeddings_semantic_search_enabled &&
        ::DiscourseAi::Embeddings.enabled?
    end
  end
end
