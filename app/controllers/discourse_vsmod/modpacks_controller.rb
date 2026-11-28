# frozen_string_literal: true

module ::DiscourseVsmod
  class ModpacksController < ::ApplicationController
    requires_plugin PLUGIN_NAME
    skip_before_action :check_xhr, only: %i[download manifest]
    skip_before_action :redirect_to_login_if_required,
                       only: %i[download manifest]
    before_action :ensure_logged_in, only: %i[import mods releases]
    before_action :find_topic, only: %i[download manifest contents]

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

    def import
      render json: { mods: ModpackManifest.mods(params.require(:manifest)) }
    end

    def index
      render json: Modpack.list(guardian, params)
    end

    def download
      release = Modpack.release(@topic, params[:version])
      send_data JSON.pretty_generate(release.slice("mods")),
                filename: "modpack.json",
                type: "application/json",
                disposition: "attachment"
    end

    def manifest
      render json:
               Modpack.release(@topic, params[:version]).merge(
                 "modpackName" => @topic.title
               )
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
                   .map { |project| project.slice("assetid", "name") }
             }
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
