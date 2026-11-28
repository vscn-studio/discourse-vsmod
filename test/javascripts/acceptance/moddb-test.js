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
    server.get("/discourse-ai/embeddings/semantic-search", (request) => {
      if (request.queryParams.q.includes("error")) {
        return helper.response(429, { errors: ["Search rate limit reached"] });
      }
      return helper.response({
        posts: request.queryParams.q.endsWith(" in:vsmod")
          ? [{ topic_id: 55 }]
          : [],
      });
    });
    server.get("/moddb/search-results.json", () =>
      helper.response({
        items: [
          {
            assetid: 12034,
            name: "AI matched mod",
            author: "Author",
            tags: [],
            downloads: 5,
            comments: 0,
            topic_url: "/t/ai-matched-mod/55",
            local_replies: 2,
          },
        ],
      })
    );
    server.get("/moddb/mods.json", (request) =>
      helper.response({
        items: [
          {
            assetid: 12034,
            modid: 890,
            modidstrs: [],
            name: "A project without a package ID",
            author: "Author",
            summary: "Description",
            downloads: 5,
            comments: 0,
            tags: [],
          },
        ],
        total: 30,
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

  test("uses native AI search and displays matching mod cards", async function (assert) {
    await visit("/moddb?search_mode=semantic&q=help%20with%20farming");
    assert.dom(".vsmod-card__title").hasText("AI matched mod");
    assert.dom(".vsmod-card").hasAttribute("href", "/t/ai-matched-mod/55");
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
