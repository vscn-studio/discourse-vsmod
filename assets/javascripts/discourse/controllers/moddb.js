import { cached, tracked } from "@glimmer/tracking";
import Controller from "@ember/controller";
import { action } from "@ember/object";
import { service } from "@ember/service";

export default class ModdbController extends Controller {
  @service router;

  @tracked q = "";
  @tracked category = "mods";
  @tracked search_mode = "keyword";
  @tracked game_version = "";
  @tracked tags = "";
  @tracked author_id = "";
  @tracked author_name = "";
  @tracked sort = "updated";
  @tracked page = 1;
  @tracked open = "";
  queryParams = [
    "q",
    "category",
    "search_mode",
    "game_version",
    "tags",
    "author_id",
    "author_name",
    "sort",
    "page",
    "open",
  ];

  @cached
  get filterData() {
    return {
      q: this.q,
      category: this.category,
      search_mode: this.search_mode,
      game_version: this.game_version,
      tags: this.tags,
      author_id: this.author_id,
      author_name: this.author_name,
      sort: this.sort,
    };
  }

  @action
  applyFilters(data) {
    return this.router.transitionTo("moddb", {
      queryParams: { ...data, page: 1, open: "" },
    });
  }

  @action
  changePage(page) {
    return this.router.transitionTo("moddb", {
      queryParams: { page, open: "" },
    });
  }

  @action
  retry() {
    return this.send("refreshModel");
  }
}
