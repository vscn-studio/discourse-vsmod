# frozen_string_literal: true

module ::DiscourseVsmod
  class ModpacksController < ::ApplicationController
    requires_plugin PLUGIN_NAME
    skip_before_action :check_xhr, only: :download
    before_action :ensure_logged_in, only: :import

    def import
      render json: { manifest: Modpack.parse(params.require(:manifest)) }
    end

    def index
      render json: Modpack.list(guardian, params)
    end

    def download
      topic = Modpack.visible_topics(guardian).find_by(id: params[:topic_id])
      raise Discourse::NotFound unless topic && guardian.can_see?(topic)
      send_data JSON.pretty_generate(Modpack.manifest(topic)),
                filename: "modpack.json",
                type: "application/json",
                disposition: "attachment"
    end
  end
end
