import { action } from "@ember/object";
import { cancel, later } from "@ember/runloop";
import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";
import { i18n } from "discourse-i18n";

export default class ModdbRoute extends DiscourseRoute {
  queryParams = {
    q: { refreshModel: true },
    category: { refreshModel: true },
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
      if (params.category === "modpacks") {
        const result = await ajax("/moddb/modpacks.json", {
          data: { q: params.q, page: params.page },
        });
        return { ...result, filters: { tags: [], gameversions: [] } };
      }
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
        let result = { items: [] };
        if (params.q?.trim()) {
          result = await ajax("/moddb/search-results.json", {
            data: { q: params.q.trim(), category: params.category },
          });
        }
        return {
          ...result,
          total: result.items.length,
          page: 1,
          per_page: Math.max(result.items.length, 1),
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

  afterModel(model) {
    cancel(this.translationRefresh);
    if (model.translation_pending || model.indexing) {
      this.translationRefresh = later(
        this,
        this.refresh,
        model.translation_pending ? 15000 : 60000
      );
    }
  }

  deactivate() {
    cancel(this.translationRefresh);
    super.deactivate(...arguments);
  }

  @action
  refreshModel() {
    return this.refresh();
  }
}
