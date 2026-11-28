# frozen_string_literal: true

module ::DiscourseVsmod
  class ModpackResources
    def self.icon?(upload)
      upload.width.to_i.positive? && upload.height.to_i.positive? &&
        %w[png jpg jpeg webp].include?(upload.extension)
    end

    def self.ids(manifest)
      manifest
        .fetch("releases")
        .flat_map do |release|
          [
            release["iconUploadId"],
            *Array(release["modConfigs"]).map { |file| file["uploadId"] }
          ]
        end
        .compact
        .uniq
    end

    def self.validate!(manifest, user, previous: nil)
      all_ids = ids(manifest)
      return if all_ids.empty?
      permitted = previous ? ids(ModpackManifest.normalize(previous)) : []
      requested = all_ids - permitted
      owned =
        UserUpload.where(user_id: user.id, upload_id: requested).pluck(
          :upload_id
        )
      raise ModpackManifest::Invalid unless (requested - owned).empty?
      icons =
        manifest
          .fetch("releases")
          .filter_map { |release| release["iconUploadId"] }
          .uniq
      uploads = Upload.where(id: all_ids).index_by(&:id)
      unless uploads.size == all_ids.size &&
               icons.all? { |id| icon?(uploads.fetch(id)) }
        raise ModpackManifest::Invalid
      end
    rescue ModpackManifest::Invalid
      raise Discourse::InvalidParameters.new(I18n.t("vsmod.modpack_invalid"))
    end

    def self.url(topic, upload_id)
      "#{Discourse.base_url}/moddb/modpacks/#{topic.id}/resources/#{upload_id}"
    end

    def self.export(topic, release)
      result =
        release.except("iconUploadId", "modConfigs").merge(
          "modpackName" => topic.title,
          "modpackAuthors" => [topic.user&.username].compact,
          "modpackTags" => topic.tags.map(&:name),
          "modpackSummary" =>
            Nokogiri::HTML5
              .fragment(topic.first_post.cooked)
              .text
              .squish
              .truncate(160),
          "modpackDescription" => topic.first_post.raw,
          "modpackWebsite" => topic.url
        )
      icon_id = release["iconUploadId"]
      result["modpackIcon"] = url(topic, icon_id) if icon_id
      if release.key?("modConfigs")
        result["modConfigs"] = release["modConfigs"].map do |file|
          {
            "path" => file["path"],
            "url" =>
              file["uploadId"] ? url(topic, file["uploadId"]) : file["url"]
          }
        end
      end
      result
    end

    def self.sync(field)
      manifest = ModpackManifest.normalize(JSON.parse(field.value))
      UploadReference.ensure_exist!(upload_ids: ids(manifest), target: field)
    end
  end
end
