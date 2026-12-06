import Component from "@glimmer/component";
import { cached, tracked } from "@glimmer/tracking";
import { fn, hash } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import { service } from "@ember/service";
import DSegmentedControl from "discourse/components/d-segmented-control";
import Form from "discourse/form-kit/components/fk/form";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import DiscourseURL from "discourse/lib/url";
import { CREATE_TOPIC } from "discourse/models/composer";
import MultiSelect from "discourse/select-kit/components/multi-select";
import { eq } from "discourse/truth-helpers";
import DButton from "discourse/ui-kit/d-button";
import dLoadingSpinner from "discourse/ui-kit/helpers/d-loading-spinner";
import { i18n } from "discourse-i18n";
import { localizeDate, tagLabel } from "../lib/vsmod-localization";
import VsmodCard from "./vsmod-card";

export default class VsmodCatalog extends Component {
  @service currentUser;
  @service router;
  @service siteSettings;
  @service composer;

  @tracked opening = false;
  @tracked selectedTags = null;
  @tracked selectedAuthor = null;
  @tracked authorResults = [];
  @tracked authorSearch = "";
  @tracked searchingAuthors = false;

  authorRequest = 0;

  get categoryOptions() {
    return [
      { value: "mods", label: i18n("vsmod.category_mods") },
      { value: "server_tweaks", label: i18n("vsmod.category_server_tweaks") },
      { value: "modpacks", label: i18n("vsmod.modpack.category") },
    ];
  }

  get selectedCategory() {
    if (this.isModpacks) {
      return "modpacks";
    }
    return this.args.filterData.category === "server_tweaks"
      ? "server_tweaks"
      : "mods";
  }

  @action
  changeCategory(category) {
    return this.args.applyFilters({
      ...this.args.filterData,
      category,
      tags:
        (category === "modpacks") === this.isModpacks
          ? this.args.filterData.tags
          : "",
      search_mode:
        category === "modpacks" ? "keyword" : this.args.filterData.search_mode,
    });
  }

  get isModpacks() {
    return this.args.filterData.category === "modpacks";
  }

  get searchLabel() {
    return i18n(this.isModpacks ? "vsmod.modpack.search" : "vsmod.search");
  }

  @action
  async publishModpack() {
    if (!this.currentUser) {
      return this.router.transitionTo("login");
    }
    return this.composer.open({
      action: CREATE_TOPIC,
      draftKey: this.composer.topicDraftKey,
      draftSequence: 0,
      categoryId:
        Number(this.siteSettings.vsmod_modpack_category_id) || undefined,
      vsmod_manifest: JSON.stringify({
        releases: [{ gameVersion: "", modpackVersion: "1.0.0", mods: [] }],
      }),
    });
  }

  get selectedTagIds() {
    return (
      this.selectedTags ??
      String(this.args.filterData.tags || "")
        .split(",")
        .filter(Boolean)
    );
  }

  @cached
  get tagOptions() {
    return (this.args.model.filters?.tags ?? []).map((tag) => ({
      id: String(tag.tagid),
      source: tag.name,
      name: this.isModpacks
        ? tag.name
        : tagLabel(tag.name, tag.translated_name),
    }));
  }

  @cached
  get tagsByName() {
    return new Map(
      this.tagOptions.map((tag) => [tag.source.toLowerCase(), tag])
    );
  }

  get previousPage() {
    return this.args.model.page - 1;
  }

  get nextPage() {
    return this.args.model.page + 1;
  }

  get hasPrevious() {
    return this.args.model.page > 1;
  }

  get hasNext() {
    return (
      this.args.model.page * this.args.model.per_page < this.args.model.total
    );
  }

  get resultText() {
    return i18n(this.isModpacks ? "vsmod.modpack.results" : "vsmod.results", {
      count: this.args.model.total || 0,
    });
  }

  get fetchedAt() {
    return localizeDate(this.args.model.fetched_at);
  }

  @action
  async resumePending() {
    const pending = this.args.pendingAsset;
    if (
      pending &&
      this.currentUser &&
      sessionStorage.getItem("vsmod-pending-asset") === String(pending)
    ) {
      sessionStorage.removeItem("vsmod-pending-asset");
      await this.openProject(Number(pending));
    }
  }

  @action
  async openCard(item, event) {
    if (item.topic_unavailable) {
      event.preventDefault();
      return;
    }
    if (
      item.topic_url ||
      event.ctrlKey ||
      event.metaKey ||
      event.shiftKey ||
      event.altKey
    ) {
      return;
    }
    event.preventDefault();
    await this.openProject(item.assetid);
  }

  @action
  openPending() {
    return this.openProject(Number(this.args.pendingAsset));
  }

  async openProject(assetId) {
    if (this.opening || !Number.isSafeInteger(assetId) || assetId <= 0) {
      return;
    }
    if (!this.currentUser) {
      sessionStorage.setItem("vsmod-pending-asset", String(assetId));
      await this.router.transitionTo("moddb", {
        queryParams: { open: String(assetId) },
      });
      return this.router.transitionTo("login");
    }
    this.opening = true;
    try {
      const result = await ajax(`/moddb/projects/${assetId}/topic.json`, {
        type: "POST",
      });
      DiscourseURL.routeTo(result.topic_url);
    } catch (error) {
      popupAjaxError(error);
    } finally {
      if (!this.isDestroying && !this.isDestroyed) {
        this.opening = false;
      }
    }
  }

  @action
  chooseTags(values) {
    this.selectedTags = (values || []).map((value) =>
      String(typeof value === "object" ? value.id : value)
    );
  }

  @action
  async findAuthors() {
    const request = ++this.authorRequest;
    this.searchingAuthors = true;
    try {
      const result = await ajax(
        this.isModpacks
          ? "/moddb/modpacks/authors.json"
          : "/moddb/authors.json",
        {
          data: { name: this.authorSearch },
        }
      );
      if (!this.isDestroying && request === this.authorRequest) {
        this.authorResults = result.authors;
      }
    } catch (error) {
      popupAjaxError(error);
    } finally {
      if (!this.isDestroying) {
        this.searchingAuthors = false;
      }
    }
  }

  @action
  setAuthorSearch(event) {
    this.authorSearch = event.target.value;
  }

  @action
  chooseAuthor(author) {
    this.selectedAuthor = author;
    this.authorResults = [];
  }

  @action
  clearAuthor() {
    this.selectedAuthor = { userid: "", name: "" };
  }

  get authorName() {
    return this.selectedAuthor?.name ?? this.args.filterData.author_name;
  }

  @action
  applyFilters(data) {
    return this.args.applyFilters({
      ...data,
      category: this.selectedCategory,
      tags: this.selectedTags?.join(",") ?? this.args.filterData.tags,
      author_id: this.selectedAuthor?.userid ?? this.args.filterData.author_id,
      author_name: this.authorName,
    });
  }

  skipDirtyCheck() {
    return false;
  }

  @action
  clearFilters() {
    this.selectedTags = [];
    this.selectedAuthor = null;
    return this.args.applyFilters({
      q: "",
      category: this.selectedCategory,
      search_mode: "keyword",
      game_version: "",
      tags: "",
      author_id: "",
      author_name: "",
      sort: "updated",
    });
  }

  <template>
    <div class="vsmod-catalog__opening-status" role="status" aria-atomic="true">
      {{#if this.opening}}
        <div class="vsmod-catalog__opening-notice">
          <div aria-hidden="true">{{dLoadingSpinner size="small"}}</div>
          <span>{{i18n "vsmod.opening"}}</span>
        </div>
      {{/if}}
    </div>
    <section class="vsmod-catalog" {{didInsert this.resumePending}}>
      <header class="vsmod-catalog__header">
        <h1>{{i18n "vsmod.title"}}</h1>
        <p>{{i18n "vsmod.intro"}}</p>
      </header>
      <Form
        @data={{@filterData}}
        @onSubmit={{this.applyFilters}}
        @onDirtyCheck={{this.skipDirtyCheck}}
        class="vsmod-catalog__filters"
        as |form data|
      >
        <div
          class="vsmod-catalog__fields
            {{if
              (if this.isModpacks false (eq data.search_mode 'semantic'))
              'vsmod-catalog__fields--semantic'
            }}"
        >
          <div class="vsmod-catalog__field vsmod-catalog__field--search">
            <div class="vsmod-catalog__search-controls">
              <form.Field
                @name="q"
                @title={{this.searchLabel}}
                @type="input"
                as |field|
              >
                <field.Control
                  @type="search"
                  maxlength="100"
                  minlength={{if
                    (if this.isModpacks false (eq data.search_mode "semantic"))
                    this.siteSettings.min_search_term_length
                  }}
                />
              </form.Field>
              {{#unless this.isModpacks}}
                {{#if @model.filters.semantic_search_enabled}}
                  <form.Field
                    @name="search_mode"
                    @title={{i18n "vsmod.search_mode"}}
                    @type="select"
                    as |field|
                  >
                    <field.Control @includeNone={{false}} as |select|>
                      <select.Option @value="keyword">{{i18n
                          "vsmod.keyword_search"
                        }}</select.Option>
                      <select.Option @value="semantic">{{i18n
                          "vsmod.semantic_search"
                        }}</select.Option>
                    </field.Control>
                  </form.Field>
                {{/if}}
              {{/unless}}
            </div>
          </div>
          {{#unless (eq data.search_mode "semantic")}}
            <div class="vsmod-catalog__tags">
              <span class="vsmod-catalog__label">{{i18n "vsmod.tags"}}</span>
              <div id="vsmod-tags" class="vsmod-catalog__tag-select">
                <MultiSelect
                  @id="vsmod-tags-select"
                  @content={{this.tagOptions}}
                  @value={{this.selectedTagIds}}
                  @onChange={{this.chooseTags}}
                  @options={{hash
                    none="vsmod.any_tag"
                    headerAriaLabel=(i18n "vsmod.tags")
                  }}
                />
              </div>
            </div>
            <div class="vsmod-catalog__field vsmod-catalog__field--version">
              <form.Field
                @name="game_version"
                @title={{i18n "vsmod.game_version"}}
                @type="select"
                as |field|
              >
                <field.Control
                  @nonePlaceholder={{i18n "vsmod.any_version"}}
                  as |select|
                >
                  {{#each
                    @model.filters.gameversions
                    as |version|
                  }}<select.Option
                      @value={{version.name}}
                    >{{version.name}}</select.Option>{{/each}}
                </field.Control>
              </form.Field>
            </div>
            <div class="vsmod-catalog__field vsmod-catalog__field--sort">
              <form.Field
                @name="sort"
                @title={{i18n "vsmod.sort"}}
                @type="select"
                as |field|
              >
                <field.Control @includeNone={{false}} as |select|>
                  <select.Option @value="updated">{{i18n
                      "vsmod.sort_updated"
                    }}</select.Option>
                  <select.Option @value="popular">{{i18n
                      "vsmod.sort_popular"
                    }}</select.Option>
                  <select.Option @value="downloads">{{i18n
                      "vsmod.sort_downloads"
                    }}</select.Option>
                </field.Control>
              </form.Field>
            </div>
            <div class="vsmod-catalog__author">
              <label for="vsmod-author">{{i18n "vsmod.author"}}</label>
              <div class="vsmod-catalog__author-search">
                <input
                  id="vsmod-author"
                  value={{this.authorSearch}}
                  minlength="2"
                  maxlength="20"
                  {{on "input" this.setAuthorSearch}}
                />
                <DButton
                  @action={{this.findAuthors}}
                  @label="vsmod.find_author"
                  @isLoading={{this.searchingAuthors}}
                />
              </div>
              {{#if this.authorResults.length}}
                <div class="vsmod-catalog__author-results">
                  {{#each this.authorResults as |author|}}<DButton
                      @action={{fn this.chooseAuthor author}}
                      @translatedLabel={{author.name}}
                    />{{/each}}
                </div>
              {{/if}}
              {{#if this.authorName}}
                <div class="vsmod-catalog__author-selected">
                  <span>{{this.authorName}}</span>
                  <DButton
                    @action={{this.clearAuthor}}
                    @label="vsmod.clear_author"
                  />
                </div>
              {{/if}}
            </div>
          {{/unless}}
          <div class="vsmod-catalog__actions">
            <form.Submit @label="vsmod.apply" />
            <DButton @action={{this.clearFilters}} @label="vsmod.reset" />
          </div>
        </div>
      </Form>
      {{#if @pendingAsset}}
        <div class="vsmod-catalog__notice">
          <p>{{i18n "vsmod.open_hint"}}</p>
          <DButton
            @action={{this.openPending}}
            @label="vsmod.open_project"
            @isLoading={{this.opening}}
          />
        </div>
      {{/if}}
      <div class="vsmod-catalog__results-header">
        <DSegmentedControl
          @name="vsmod-category"
          @label="vsmod.catalog_category"
          @items={{this.categoryOptions}}
          @value={{this.selectedCategory}}
          @onSelect={{this.changeCategory}}
        />
        {{#unless @model.error}}
          <p role="status">{{this.resultText}}</p>
        {{/unless}}
        {{#if this.isModpacks}}
          <DButton
            @action={{this.publishModpack}}
            @label="vsmod.modpack.publish"
            @icon="plus"
            class="btn-primary vsmod-catalog__publish"
          />
        {{/if}}
      </div>
      {{#if @model.error}}
        <div class="vsmod-catalog__notice" role="alert">
          <p>{{if
              @model.errorMessage
              @model.errorMessage
              (i18n
                (if
                  this.isModpacks "vsmod.modpack.load_error" "vsmod.load_error"
                )
              )
            }}</p>
          <DButton @action={{@retry}} @label="vsmod.retry" />
        </div>
      {{else}}
        {{#if @model.stale}}<p class="vsmod-catalog__notice">{{i18n
              "vsmod.stale"
              date=this.fetchedAt
            }}</p>{{/if}}
        {{#if @model.semantic}}<p class="vsmod-catalog__search-hint">{{i18n
              "vsmod.semantic_hint"
            }}</p>{{/if}}
        {{#if @model.indexing}}
          <p class="vsmod-catalog__search-hint" role="status">{{i18n
              "vsmod.indexing"
              indexed=@model.indexed
              total=@model.catalog_total
            }}</p>
        {{/if}}
        <div class="vsmod-catalog__grid" aria-busy={{this.opening}}>
          {{#each @model.items key="assetid" as |item|}}<VsmodCard
              @item={{item}}
              @category={{this.selectedCategory}}
              @tagsByName={{this.tagsByName}}
              @onOpen={{this.openCard}}
            />{{else}}<p>{{i18n
                (if this.isModpacks "vsmod.modpack.empty" "vsmod.empty")
              }}</p>{{/each}}
        </div>
        {{#unless @model.semantic}}
          <nav
            class="vsmod-catalog__pagination"
            aria-label={{i18n "vsmod.pagination"}}
          >
            {{#if this.hasPrevious}}<DButton
                @action={{fn @changePage this.previousPage}}
                @label="vsmod.previous"
              />{{/if}}
            <span>{{i18n "vsmod.page" number=@model.page}}</span>
            {{#if this.hasNext}}<DButton
                @action={{fn @changePage this.nextPage}}
                @label="vsmod.next"
              />{{/if}}
          </nav>
        {{/unless}}
      {{/if}}
    </section>
  </template>
}
