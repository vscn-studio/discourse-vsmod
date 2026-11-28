import { action } from "@ember/object";
import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";
import { i18n } from "discourse-i18n";

export default class ModdbRoute extends DiscourseRoute {
  queryParams = {
    q: { refreshModel: true },
    search_mode: { refreshModel: true },
    game_version: { refreshModel: true },
    tags: { refreshModel: true },
    author_id: { refreshModel: true },
    author_name: { refreshModel: true },
    sort: { refreshModel: true },
    page: { refreshModel: true },
    open: { refreshModel: true },
  };

  async model(params) {
    let filters;
    try {
      if (params.search_mode === "semantic") {
        filters = await ajax("/moddb/filters.json");
        if (!filters.semantic_search_enabled) {
          return {
            error: true,
            errorMessage: i18n("vsmod.semantic_unavailable"),
            items: [],
            filters,
          };
        }
        let items = [];
        if (params.q?.trim()) {
          const results = await ajax(
            "/discourse-ai/embeddings/semantic-search",
            {
              data: { q: `${params.q.trim()} in:vsmod` },
            }
          );
          const topicIds = (results.posts || []).map((post) => post.topic_id);
          if (topicIds.length) {
            ({ items } = await ajax("/moddb/search-results.json", {
              data: { topic_ids: topicIds },
            }));
          }
        }
        return {
          items,
          total: items.length,
          page: 1,
          per_page: Math.max(items.length, 1),
          filters,
          semantic: true,
        };
      }
      const [catalog, metadata] = await Promise.all([
        ajax("/moddb/mods.json", { data: params }),
        ajax("/moddb/filters.json"),
      ]);
      return { ...catalog, filters: metadata };
    } catch (error) {
      return {
        error: true,
        errorMessage:
          error.jqXHR?.responseJSON?.errors?.[0] ||
          (params.search_mode === "semantic"
            ? i18n("vsmod.semantic_error")
            : undefined),
        items: [],
        filters: filters || { tags: [], gameversions: [] },
      };
    }
  }

  titleToken() {
    return i18n("vsmod.title");
  }

  @action
  refreshModel() {
    return this.refresh();
  }
}
