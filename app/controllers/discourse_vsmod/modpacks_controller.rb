# frozen_string_literal: true

module ::DiscourseVsmod
  class ModpacksController < ::ApplicationController
    requires_plugin PLUGIN_NAME
    skip_before_action :check_xhr, only: %i[download manifest resource]
    skip_before_action :redirect_to_login_if_required,
                       only: %i[download manifest resource]
    before_action :ensure_logged_in,
                  only: %i[import mods details releases upload preview_auto_sync]
    before_action :find_topic, only: %i[download manifest contents resource]

    rescue_from ModpackManifest::Invalid do
      render json: {
               errors: [I18n.t("vsmod.modpack_invalid")]
             },
             status: :bad_request
    end

    rescue_from ::DiscourseVsmod::Api::Error do
      render json: {
               errors: [I18n.t("vsmod.api_error")]
             },
             status: :service_unavailable
    end

    rescue_from ::DiscourseVsmod::ModpackAutoSync::Error do
      render json: {
               errors: [I18n.t("vsmod.modpack_sync_preview_error")]
             },
             status: :unprocessable_entity
    end

    def import
      render json: ModpackManifest.import(params.require(:manifest))
    end

    def preview_auto_sync
      versions = params[:versions]
      raise ModpackManifest::Invalid unless versions.is_a?(Array) &&
        versions.length <= 100 &&
        versions.all? { |version| version.is_a?(String) && version.length <= 80 }
      render json: ModpackAutoSync.preview(params.require(:url), versions)
    end

    def upload
      RateLimiter.new(
        current_user,
        "uploads-per-minute",
        SiteSetting.max_uploads_per_minute,
        1.minute
      ).performed!
      file = params.require(:file)
      kind = params.require(:kind)
      unless %w[icon config].include?(kind) && file.respond_to?(:tempfile)
        raise ModpackManifest::Invalid
      end
      limit =
        (
          if kind == "icon"
            SiteSetting.max_image_size_kb
          else
            SiteSetting.max_attachment_size_kb
          end
        )
      unless file.size.between?(1, limit.kilobytes)
        raise ModpackManifest::Invalid
      end
      if kind == "icon" &&
           !File
             .extname(file.original_filename)
             .downcase
             .in?(%w[.png .jpg .jpeg .webp])
        raise ModpackManifest::Invalid
      end
      upload =
        UploadCreator.new(
          file.tempfile,
          file.original_filename,
          type: "vsmod_modpack"
        ).create_for(current_user.id)
      if upload.errors.any?
        return(
          render json: {
                   errors: upload.errors.full_messages
                 },
                 status: :unprocessable_entity
        )
      end
      if kind == "icon" && !ModpackResources.icon?(upload)
        raise ModpackManifest::Invalid
      end
      render json: {
               id: upload.id,
               url:
                 UrlHelper.cook_url(
                   upload.url,
                   secure: SiteSetting.secure_uploads? && upload.secure
                 ),
               name: file.original_filename
             }
    end

    def resource
      id = params[:upload_id].to_i
      if ModpackResources.ids(Modpack.manifest(@topic)).exclude?(id)
        raise Discourse::NotFound
      end
      upload = Upload.find_by(id: id)
      raise Discourse::NotFound unless upload
      inline = ModpackResources.icon?(upload)
      response.headers["Content-Security-Policy"] = "sandbox"
      response.headers["X-Content-Type-Options"] = "nosniff"
      if Discourse.store.external?
        redirect_to Discourse.store.url_for(upload, force_download: !inline),
                    allow_other_host: true
      else
        path = Discourse.store.path_for(upload)
        raise Discourse::NotFound unless path && File.file?(path)
        send_file path,
                  filename: upload.original_filename,
                  disposition: inline ? "inline" : "attachment"
      end
    end

    def index
      render json: Modpack.list(guardian, params)
    end

    def authors
      RateLimiter.new(
        current_user,
        "vsmod-modpack-authors:#{request.remote_ip}",
        30,
        1.minute
      ).performed!
      render json: { authors: Modpack.authors(guardian, params[:name]) }
    end

    def download
      release = Modpack.release(@topic, params[:version])
      Modpack.track_download(@topic, release["modpackVersion"])
      send_data JSON.pretty_generate(export_manifest),
                filename: "modpack.json",
                type: "application/json",
                disposition: "attachment"
    end

    def manifest
      render json: export_manifest
    end

    def contents
      limit_search!
      render json: {
               mods:
                 Modpack.contents(
                   Modpack.release(@topic, params[:version]),
                   current_user
                 )
             }
    end

    def mods
      limit_search!
      query = params[:q].to_s.strip.first(100).downcase
      matches =
        Catalog.new.all_projects.select do |project|
          ([project["name"]] + Array(project["modidstrs"])).any? do |value|
            value.to_s.downcase.include?(query)
          end
        end
      render json: {
               mods:
                 matches
                   .first(30)
                   .map do |project|
                     project
                       .slice("assetid", "name", "logo", "author", "summary")
                       .merge(
                         "logo" =>
                           Content.safe_url(
                             project["logo"] || project["logofile"] ||
                               project["logofiledb"]
                           ),
                         "url" =>
                           "https://mods.vintagestory.at/show/mod/" +
                             project["assetid"].to_i.to_s
                       )
                   end
             }
    end

    def details
      limit_search!
      ids = params[:ids].to_s.split(",").map(&:strip).uniq.first(200)
      mods = ids.map { |id| { "modId" => id, "version" => "" } }
      render json: { mods: Modpack.mod_details(mods, current_user) }
    end

    def releases
      limit_search!
      project = Catalog.new.find_asset(params[:asset_id].to_i)
      detail =
        Cache.fetch("modpack-releases:#{project["modid"]}", ttl: 10.minutes) do
          Api.new.detail(project["modid"])
        end[
          "data"
        ]
      releases =
        Array(detail["releases"]).filter_map do |release|
          id = release["modidstr"].to_s
          version = release["modversion"].to_s.strip
          next unless id.match?(/\A[a-zA-Z0-9_-]+\z/) && version.present?
          { modId: id, version: version, gameVersions: Array(release["tags"]) }
        end
      render json: {
               releases:
                 releases.uniq { |release|
                   [release[:modId].downcase, release[:version]]
                 }
             }
    end

    private

    def export_manifest
      ModpackResources.export(@topic, Modpack.release(@topic, params[:version]))
    end

    def find_topic
      @topic = Modpack.visible_topics(guardian).find_by(id: params[:topic_id])
      raise Discourse::NotFound unless @topic && guardian.can_see?(@topic)
    end

    def limit_search!
      RateLimiter.new(
        current_user,
        "vsmod-modpack-search:#{request.remote_ip}",
        60,
        1.minute
      ).performed!
    end
  end
end
