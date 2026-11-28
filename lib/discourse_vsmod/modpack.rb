# frozen_string_literal: true

module ::DiscourseVsmod
  class Modpack
    FIELD = "vsmod_modpack"
    DOWNLOADS_FIELD = "vsmod_modpack_downloads"

    def self.track_download(topic, version)
      topic.with_lock do
        field =
          TopicCustomField.find_or_initialize_by(
            topic_id: topic.id,
            name: DOWNLOADS_FIELD
          )
        downloads = field.value.present? ? JSON.parse(field.value) : {}
        downloads[version] = downloads.fetch(version, 0).to_i + 1
        field.update!(value: downloads.to_json)
      end
    end

    def self.downloads(topic)
      field =
        topic._custom_fields.detect { |custom_field|
          custom_field.name == DOWNLOADS_FIELD
        }
      downloads = field&.value
      downloads.present? ? JSON.parse(downloads) : {}
    end

    def self.stats(topic)
      {
        "author" => topic.user&.username,
        "created_at" => topic.created_at&.iso8601,
        "updated_at" => topic.bumped_at&.iso8601,
        "views" => topic.views.to_i,
        "replies" => [topic.posts_count.to_i - 1, 0].max,
        "downloads" => downloads(topic),
        "summary" =>
          Nokogiri::HTML5
            .fragment(topic.first_post.cooked)
            .text
            .squish
            .truncate(160)
      }
    end

    def self.parse(input)
      unless input.is_a?(String) && input.bytesize <= ModpackManifest::MAX_BYTES
        raise ModpackManifest::Invalid
      end
      data = JSON.parse(input)
      raise ModpackManifest::Invalid unless data.is_a?(Hash)
      ModpackManifest.normalize(data)
    rescue ModpackManifest::Invalid, JSON::ParserError
      raise Discourse::InvalidParameters.new(I18n.t("vsmod.modpack_invalid"))
    end

    def self.manifest(topic)
      data = topic.custom_fields[FIELD]
      return unless data
      ModpackManifest.normalize(data)
    end

    def self.release(topic, version)
      releases = manifest(topic).fetch("releases")
      selected =
        (
          if version.blank?
            releases.first
          else
            releases.find { |row| row["modpackVersion"] == version }
          end
        )
      selected || raise(Discourse::NotFound)
    end

    def self.contents(release, user)
      mod_details(release.fetch("mods"), user)
    end

    def self.mod_details(mods, user)
      projects = {}
      Catalog.new.all_projects.each do |project|
        Array(project["modidstrs"]).each do |id|
          projects[id.downcase] = project
        end
      end
      rows =
        mods
          .map do |mod|
            project = projects[mod["modId"].downcase] || {}
            project.merge(mod)
          end
      locale = AiMetadata.locale_for(user)
      translations = AiMetadata.lookup(rows, locale)
      rows.map do |row|
        translated, missing = AiMetadata.cached(row, translations)
        AiMetadata.enqueue(row, locale) if missing
        translated.slice("modId", "version", "name", "author", "summary").merge(
          "logo" =>
            Content.safe_url(
              row["logo"] || row["logofile"] || row["logofiledb"]
            ),
          "url" =>
            (
              if row["assetid"].present?
                "https://mods.vintagestory.at/show/mod/#{row["assetid"].to_i}"
              else
                nil
              end
            )
        )
      end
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
          .includes(:first_post, :user, :tags, :_custom_fields)
          .to_a
      Topic.preload_custom_fields(topics, [FIELD, DOWNLOADS_FIELD])
      items =
        topics.filter_map do |topic|
          next unless guardian.can_see?(topic)
          data = manifest(topic).fetch("releases").first
          {
            "assetid" => topic.id,
            "modpack" => true,
            "logo" =>
              (
                if data["iconUploadId"]
                  ModpackResources.url(topic, data["iconUploadId"])
                else
                  data["modpackIcon"]
                end
              ),
            "topic_url" => topic.relative_url,
            "name" => topic.title,
            "author" => topic.user&.username,
            "summary" =>
              Nokogiri::HTML5
                .fragment(topic.first_post.cooked)
                .text
                .squish
                .truncate(100),
            "tags" => topic.tags.map(&:name),
            "game_version" => data["gameVersion"],
            "version" => data["modpackVersion"],
            "mod_count" => data["mods"].length,
            "local_replies" => [topic.posts_count - 1, 0].max,
            "views" => topic.views.to_i,
            "downloads" => downloads(topic)[data["modpackVersion"]].to_i,
            "updated_at" => topic.bumped_at&.iso8601
          }
        end
      { items: items, total: total, page: page, per_page: per_page }
    end
  end
end
