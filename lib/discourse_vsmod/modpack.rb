# frozen_string_literal: true

module ::DiscourseVsmod
  class Modpack
    FIELD = "vsmod_modpack"
    def self.parse(input, title: nil, description: nil)
      unless input.is_a?(String) && input.bytesize <= ModpackManifest::MAX_BYTES
        raise ModpackManifest::Invalid
      end
      data = JSON.parse(input)
      raise ModpackManifest::Invalid unless data.is_a?(Hash)
      data["modpackName"] = title if title
      data["modpackDescription"] = description if description
      ModpackManifest.normalize(data)
    rescue ModpackManifest::Invalid, JSON::ParserError
      raise Discourse::InvalidParameters.new(I18n.t("vsmod.modpack_invalid"))
    end

    def self.manifest(topic)
      data = topic.custom_fields[FIELD]&.deep_dup
      return unless data
      data["modpackName"] = topic.title
      data["modpackDescription"] = topic.first_post.raw
      data
    end

    def self.visible_topics(guardian)
      Topic
        .listable_topics
        .visible
        .secured(guardian)
        .joins(:first_post, :_custom_fields)
        .where(topic_custom_fields: { name: FIELD })
        .where(posts: { hidden: false, deleted_at: nil })
        .where("posts.post_type = ?", Post.types[:regular])
    end

    def self.list(guardian, params)
      scope = visible_topics(guardian)
      q = params[:q].to_s.strip.first(100)
      if q.present?
        term = "%#{ActiveRecord::Base.sanitize_sql_like(q)}%"
        scope =
          scope.where(
            "topics.title ILIKE :q OR posts.raw ILIKE :q OR topic_custom_fields.value ILIKE :q",
            q: term
          )
      end
      page = [params[:page].to_i, 1].max
      per_page = 24
      total = scope.count
      topics =
        scope
          .order("topics.bumped_at DESC, topics.id DESC")
          .offset((page - 1) * per_page)
          .limit(per_page)
          .includes(:first_post, :user)
          .to_a
      Topic.preload_custom_fields(topics, [FIELD])
      items =
        topics.filter_map do |topic|
          next unless guardian.can_see?(topic)
          data = topic.custom_fields[FIELD]
          {
            "assetid" => topic.id,
            "modpack" => true,
            "topic_url" => topic.relative_url,
            "name" => topic.title,
            "author" =>
              data["modpackAuthors"].presence&.join(", ") ||
                topic.user&.username,
            "summary" =>
              data["modpackSummary"].presence ||
                Nokogiri::HTML5
                  .fragment(topic.first_post.cooked)
                  .text
                  .squish
                  .truncate(180),
            "tags" => data["modpackTags"],
            "game_version" => data["gameVersion"],
            "version" => data["modpackVersion"],
            "mod_count" => data["mods"].length,
            "local_replies" => [topic.posts_count - 1, 0].max
          }
        end
      { items: items, total: total, page: page, per_page: per_page }
    end
  end
end
