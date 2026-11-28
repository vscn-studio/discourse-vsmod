# frozen_string_literal: true

module ::DiscourseVsmod
  class CatalogCategory
    def self.server_tweak_ids
      Cache.fetch(
        "server-tweak-assets",
        ttl: SiteSetting.vsmod_catalog_cache_minutes.minutes
      ) do
        api = Api.new
        paths = api.server_tweak_paths.to_set
        ids =
          paths.filter_map do |path|
            match = %r{\A/show/mod/(\d+)\z}.match(path)
            match[1].to_i if match
          end
        Catalog
          .new(api: api)
          .all_projects
          .each do |row|
            if row["urlalias"].present? && paths.include?("/#{row["urlalias"]}")
              ids << row["assetid"].to_i
            end
          end
        ids.uniq
      end[
        "data"
      ].to_set
    end

    def self.filter(entries, category)
      ids = server_tweak_ids.to_a
      if category == "server_tweaks"
        entries.where(asset_id: ids)
      else
        entries.where.not(asset_id: ids)
      end
    end
  end
end
