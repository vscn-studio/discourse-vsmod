import { click, currentURL, visit } from "@ember/test-helpers";
import { test } from "qunit";
import { acceptance } from "discourse/tests/helpers/qunit-helpers";

acceptance("Vintage Story mod library", function (needs) {
  needs.settings({ vsmod_enabled: true });

  needs.pretender((server, helper) => {
    server.get("/moddb/filters.json", () =>
      helper.response({
        tags: [{ tagid: 2, name: "Utility" }],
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
            tags: [],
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
    assert.dom(".vsmod-card").hasAttribute("href", "/moddb?open=12034");
    await click(".vsmod-catalog__pagination button:last-child");
    assert.true(currentURL().includes("page=2"));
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

  test("displays a semantic match without a local topic", async function (assert) {
    await visit("/moddb?search_mode=semantic&q=help%20with%20farming");
    assert.dom(".vsmod-card__title").hasText("AI matched mod");
    assert.dom(".vsmod-card").hasAttribute("href", "/moddb?open=12034");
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
