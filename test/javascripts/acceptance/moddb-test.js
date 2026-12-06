import {
  click,
  currentURL,
  find,
  triggerEvent,
  visit,
  waitUntil,
} from "@ember/test-helpers";
import { test } from "qunit";
import { acceptance } from "discourse/tests/helpers/qunit-helpers";
import selectKit from "discourse/tests/helpers/select-kit-helper";

acceptance("Vintage Story mod library", function (needs) {
  needs.settings({ vsmod_enabled: true });

  needs.pretender((server, helper) => {
    server.get("/moddb/modpacks.json", () =>
      helper.response({
        items: [
          {
            assetid: 45,
            modpack: true,
            name: "An example modpack",
            author: "Example author",
            summary: "A collection of mods",
            tags: ["Survival"],
            game_version: "1.22.7",
            version: "1.0.0",
            mod_count: 2,
            local_replies: 0,
            topic_url: "/t/example-modpack/45",
          },
        ],
        total: 1,
        page: 1,
        per_page: 24,
        filters: {
          tags: [{ tagid: 19, name: "Survival" }],
          gameversions: [{ name: "1.22.7" }],
        },
      })
    );
    server.get("/moddb/filters.json", () =>
      helper.response({
        tags: [
          { tagid: 2, name: "Custom feature", translated_name: "自定义功能" },
        ],
        gameversions: [{ name: "1.21.0" }],
        semantic_search_enabled: true,
      })
    );
    server.get("/moddb/search-results.json", (request) => {
      if (request.queryParams.q.includes("error")) {
        return helper.response(429, { errors: ["Search rate limit reached"] });
      }
      return helper.response({
        items: [
          {
            assetid: 12034,
            name:
              request.queryParams.category === "server_tweaks"
                ? "AI matched server tweak"
                : "AI matched mod",
            author: "Author",
            tags: [],
            downloads: 5,
            comments: 0,
            topic_url: null,
          },
        ],
      });
    });
    server.get("/moddb/mods.json", (request) =>
      helper.response({
        items: [
          {
            assetid: 12034,
            modid: 890,
            modidstrs: [],
            name:
              request.queryParams.category === "server_tweaks"
                ? "A server tweak"
                : "A project without a package ID",
            author: "Author",
            summary: "Description",
            downloads: 5,
            comments: 0,
            source_tags: ["Custom feature"],
            tags: ["自定义功能"],
          },
        ],
        total: request.queryParams.category === "server_tweaks" ? 1 : 30,
        page: Number(request.queryParams.page || 1),
        per_page: 24,
      })
    );
  });

  test("shows the catalog and stores pagination in the URL", async function (assert) {
    await visit("/moddb");
    assert.dom(".vsmod-card").exists();
    assert.dom(".vsmod-card__link").hasAttribute("href", "/moddb?open=12034");
    await click(".vsmod-catalog__pagination button:last-child");
    assert.true(currentURL().includes("page=2"));
  });

  test("uses the same tag label in the dropdown and card and follows its ID without opening a topic", async function (assert) {
    await visit("/moddb?category=server_tweaks&page=2");
    const selector = selectKit("#vsmod-tags-select");
    await selector.expand();
    assert.dom('.select-kit-row[data-value="2"]').hasText("自定义功能");
    await selector.collapse();
    assert.dom(".vsmod-card__tags a").hasText("自定义功能");
    await click(".vsmod-card__tags a");
    assert.true(currentURL().includes("tags=2"));
    assert.true(currentURL().includes("category=server_tweaks"));
    assert.false(currentURL().includes("page=2"));
    assert.false(currentURL().includes("open="));
  });

  test("opening a shared project URL does not create a topic from a GET", async function (assert) {
    await visit("/moddb?open=12034");
    assert.dom(".vsmod-catalog__notice button").exists();
    assert.dom(".vsmod-card").exists();
    assert.true(currentURL().includes("open=12034"));
  });

  test("switches category before the result count and resets pagination", async function (assert) {
    await visit("/moddb?page=2&q=tools");
    assert
      .dom('.vsmod-catalog__results-header input[value="mods"]')
      .isChecked();

    await click('.vsmod-catalog__results-header input[value="server_tweaks"]');

    assert.true(currentURL().includes("category=server_tweaks"));
    assert.true(currentURL().includes("q=tools"));
    assert.false(currentURL().includes("page=2"));
    assert.dom(".vsmod-card__title").hasText("A server tweak");
    assert
      .dom('.vsmod-catalog__results-header [role="status"]')
      .hasText("1 project");
    assert.dom(".vsmod-catalog__pagination button").doesNotExist();

    await click('.vsmod-catalog__results-header input[value="mods"]');

    assert.dom(".vsmod-card__title").hasText("A project without a package ID");
    assert
      .dom('.vsmod-catalog__results-header [role="status"]')
      .hasText("30 projects");
  });

  test("scopes semantic search to the selected category", async function (assert) {
    await visit("/moddb?search_mode=semantic&q=help%20with%20farming");
    await click('.vsmod-catalog__results-header input[value="server_tweaks"]');

    assert.dom(".vsmod-card__title").hasText("AI matched server tweak");
    assert.true(currentURL().includes("search_mode=semantic"));
    assert.true(currentURL().includes("category=server_tweaks"));
  });

  test("switches to local modpacks and clears the official semantic search mode", async function (assert) {
    await visit("/moddb?search_mode=semantic&q=survival&page=2");
    await click('.vsmod-catalog__results-header input[value="modpacks"]');

    assert.true(currentURL().includes("category=modpacks"));
    assert.false(currentURL().includes("search_mode=semantic"));
    assert.false(currentURL().includes("page=2"));
    assert.dom(".vsmod-card__title").hasText("An example modpack");
    assert
      .dom(".vsmod-card__link")
      .hasAttribute("href", "/t/example-modpack/45");
    assert.dom(".vsmod-catalog__publish").hasText("Publish modpack");
    assert.dom(".vsmod-catalog__tags").exists();
    assert.dom(".vsmod-catalog__author").exists();
    assert
      .dom('.vsmod-catalog__results-header [role="status"]')
      .hasText("1 modpack");
    assert.dom(".vsmod-card__tags a").hasText("Survival");
    await click(".vsmod-card__tags a");
    assert.true(currentURL().includes("tags=19"));
    assert.true(currentURL().includes("category=modpacks"));
  });

  test("displays a semantic match without a local topic", async function (assert) {
    await visit("/moddb?search_mode=semantic&q=help%20with%20farming");
    assert.dom(".vsmod-card__title").hasText("AI matched mod");
    assert.dom(".vsmod-card__link").hasAttribute("href", "/moddb?open=12034");
    assert.dom(".vsmod-catalog__search-hint").exists();
    assert.dom(".vsmod-catalog__tags").doesNotExist();
    assert.dom(".vsmod-catalog__pagination").doesNotExist();
    assert.true(currentURL().includes("search_mode=semantic"));
  });

  test("displays errors returned by native AI search", async function (assert) {
    await visit("/moddb?search_mode=semantic&q=error");
    assert
      .dom('.vsmod-catalog__notice[role="alert"]')
      .hasText("Search rate limit reached Retry");
    assert.dom(".vsmod-card").doesNotExist();
  });
});

acceptance("Modpack composer", function (needs) {
  needs.user();
  needs.settings({ vsmod_enabled: true, vsmod_modpack_category_id: 1 });
  needs.site({
    categories: [{ id: 1, name: "Modpacks", slug: "modpacks", permission: 1 }],
  });

  const manifest = {
    modpackName: "Imported modpack",
    gameVersion: "1.22.7",
    modpackVersion: "1.0.0",
    modpackAuthors: ["Example author"],
    modpackTags: ["Survival"],
    modpackSummary: "A collection of mods",
    modpackDescription: "Description imported from the manifest.",
    modpackWebsite: "",
    mods: [{ modId: "example", version: "1.2.3" }],
  };

  needs.pretender((server, helper) => {
    server.get("/moddb/modpacks.json", () =>
      helper.response({ items: [], total: 0, page: 1, per_page: 24 })
    );
    server.post("/moddb/modpacks/import.json", () =>
      helper.response({
        mods: manifest.mods,
        gameVersion: manifest.gameVersion,
        modpackVersion: manifest.modpackVersion,
      })
    );
  });

  test("opens the native composer and imports pinned mods into a release", async function (assert) {
    await visit("/moddb?category=modpacks");
    await click(".vsmod-catalog__publish");
    assert.dom("#reply-control .vsmod-modpack-composer").exists();
    const model = this.container.lookup("service:composer").model;
    const title = model.title;
    const reply = model.reply;

    await click(".vsmod-modpack-editor__settings");
    const input = find(
      '.vsmod-modpack-settings input[accept=".json,application/json"]'
    );
    Object.defineProperty(input, "files", {
      configurable: true,
      value: [
        new File([JSON.stringify(manifest)], "modpack.json", {
          type: "application/json",
        }),
      ],
    });
    await triggerEvent(input, "change");
    await waitUntil(() =>
      find(".vsmod-modpack-settings [role=status]")?.textContent.includes(
        "modpack.json"
      )
    );
    await click(".vsmod-modpack-settings__save");

    assert.strictEqual(model.title, title);
    assert.strictEqual(model.reply, reply);
    assert.deepEqual(JSON.parse(model.vsmodManifest).releases[0], {
      gameVersion: "1.22.7",
      modpackVersion: "1.0.0",
      mods: manifest.mods,
    });
    assert.dom(".vsmod-modpack-editor__mods").doesNotExist();
    await click(".vsmod-modpack-editor__toggle");
    assert.dom(".vsmod-modpack-editor__mods strong").hasText("example");
    assert.dom(".vsmod-modpack-editor__mods span").hasText("1.2.3");
  });
});
