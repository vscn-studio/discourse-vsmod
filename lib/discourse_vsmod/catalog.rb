# frozen_string_literal: true

module ::DiscourseVsmod
  class Catalog
    PAGE_SIZE = 24
    SORTS = {
      "updated" => "lastreleased",
      "downloads" => "downloads",
      "popular" => "trendingpoints"
    }.freeze

    def initialize(api: Api.new)
      @api = api
    end

    def list(params = {})
      query = query_params(params)
      result =
        Cache.fetch(
          "mods:#{query.to_json}",
          ttl: SiteSetting.vsmod_catalog_cache_minutes.minutes
        ) do
          rows = @api.get("mods", query)["mods"]
          raise Api::Error, "Invalid ModDB list" unless rows.is_a?(Array)
          rows
            .select do |row|
              row.is_a?(Hash) && row["assetid"].to_i.positive? &&
                row["modid"].to_i.positive?
            end
            .uniq { |row| row["assetid"].to_i }
        end
      tweak_ids = CatalogCategory.server_tweak_ids
      server_tweaks = params[:category] == "server_tweaks"
      rows =
        result["data"].select do |row|
          tweak_ids.include?(row["assetid"].to_i) == server_tweaks
        end
      page = [params[:page].to_i, 1].max
      {
        items: rows.slice((page - 1) * PAGE_SIZE, PAGE_SIZE) || [],
        total: rows.size,
        page: page,
        per_page: PAGE_SIZE,
        stale: result["stale"],
        fetched_at: result["fetched_at"]
      }
    end

    def find_asset(asset_id)
      all_projects.find { |row| row["assetid"].to_i == asset_id } ||
        raise(Discourse::NotFound)
    end

    def all_projects
      result =
        Cache.fetch(
          "all-projects",
          ttl: SiteSetting.vsmod_catalog_cache_minutes.minutes
        ) do
          rows = @api.get("mods")["mods"]
          raise Api::Error, "Invalid ModDB list" unless rows.is_a?(Array)
          rows.select do |row|
            row.is_a?(Hash) && row["assetid"].to_i.positive? &&
              row["modid"].to_i.positive?
          end
        end
      result["data"]
    end

    def filters
      Cache.fetch("filters", ttl: 24.hours) do
        {
          "tags" => metadata("tags"),
          "gameversions" => metadata("gameversions")
        }
      end[
        "data"
      ]
    end

    def authors(name)
      name = name.to_s.strip[0, 20]
      return [] if name.size < 2
      Cache.fetch("authors:#{name.downcase}", ttl: 10.minutes) do
        rows = @api.get("authors", name: name)["authors"]
        unless rows.is_a?(Array) && rows.all? { |row| row.is_a?(Hash) }
          raise Api::Error, "Invalid ModDB authors"
        end
        rows
      end[
        "data"
      ]
    end

    private

    def metadata(key)
      rows = @api.get(key)[key]
      unless rows.is_a?(Array) &&
               rows.all? { |row| row.is_a?(Hash) && row["name"].is_a?(String) }
        raise Api::Error, "Invalid ModDB #{key}"
      end
      rows
    end

    def query_params(params)
      query = {
        "orderby" => SORTS.fetch(params[:sort].to_s, "lastreleased"),
        "orderdirection" => "desc"
      }
      text = params[:q].to_s.strip[0, 100]
      query["text"] = text if text.present?
      version = params[:game_version].to_s[0, 40]
      query["gv"] = version if version.match?(
        /\A\d+\.\d+\.\d+(?:-[a-zA-Z0-9.]+)?\z/
      )
      author = params[:author_id].to_i
      query["author"] = author if author.positive?
      tags =
        params[:tags]
          .to_s
          .split(",")
          .map(&:to_i)
          .select(&:positive?)
          .uniq
          .sort
          .take(20)
      query["tagids[]"] = tags if tags.present?
      query
    end
  end
end
