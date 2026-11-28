import { click, render } from "@ember/test-helpers";
import { module, test } from "qunit";
import { restoreBaseUri, setupURL } from "discourse/lib/get-url";
import { setupRenderingTest } from "discourse/tests/helpers/component-test";
import pretender, { response } from "discourse/tests/helpers/create-pretender";
import VsmodModpackTopic from "discourse/plugins/discourse-vsmod/discourse/components/vsmod-modpack-topic";

module("Integration | Component | Modpack download", function (hooks) {
  setupRenderingTest(hooks);

  hooks.afterEach(() => restoreBaseUri());

  test("shows independent releases and lazily expands their mod cards", async function (assert) {
    const versions = [];
    pretender.get("/moddb/modpacks/42/contents.json", (request) => {
      versions.push(request.queryParams.version);
      return response({
        mods: [
          {
            modId: "example",
            version: request.queryParams.version,
            name: "Example mod",
            author: "ExampleAuthor",
            summary: "A useful mod.",
            logo: "https://cdn.example.com/mod.png",
          },
        ],
      });
    });
    this.outletArgs = {
      post: this.owner.lookup("service:store").createRecord("post", {
        topic_id: 42,
        post_number: 1,
        username: "PackAuthor",
        cooked: "<p>Pack introduction</p>",
        vsmod_modpack: {
          releases: ["2.0.0", "1.0.0"].map((version) => ({
            gameVersion: "1.22.7",
            modpackVersion: version,
            mods: [{ modId: "example", version }],
          })),
        },
      }),
    };
    await render(
      <template><VsmodModpackTopic @outletArgs={{this.outletArgs}} /></template>
    );
    assert.dom(".vsmod-topic__meta").includesText("PackAuthor");
    assert.dom(".vsmod-topic__description").hasText("Pack introduction");
    await click(".vsmod-topic__tabs .btn:last-child");
    assert.dom(".vsmod-release").exists({ count: 2 });
    const toggles = this.element.querySelectorAll(
      ".vsmod-modpack-topic__mods > .btn"
    );
    const contentsId = toggles[1].getAttribute("aria-controls");
    assert.true(Boolean(contentsId), "each toggle identifies its contents");
    assert.notStrictEqual(
      toggles[0].getAttribute("aria-controls"),
      contentsId,
      "release contents have distinct IDs"
    );
    assert
      .dom(".vsmod-release:first-child .raw-link")
      .hasAttribute("href", "/moddb/modpacks/42/download.json?version=2.0.0");
    assert.deepEqual(
      versions,
      [],
      "collapsing versions avoids metadata requests"
    );
    await click(".vsmod-release:last-child .vsmod-modpack-topic__mods > .btn");
    assert.dom(`#${contentsId}`).exists();
    assert.deepEqual(versions, ["1.0.0"]);
    assert.dom(".vsmod-modpack-topic__mod-card").includesText("Example mod");
    assert.dom(".vsmod-modpack-topic__mod-card").includesText("ExampleAuthor");
    assert
      .dom(".vsmod-modpack-topic__mod-card a[href^='vintagestorymodinstall:']")
      .hasAttribute("href", "vintagestorymodinstall://example@1.0.0");
    await click(".vsmod-release:last-child .vsmod-modpack-topic__mods > .btn");
    assert.dom(".vsmod-modpack-topic__mod-card").doesNotExist();
    assert
      .dom(".vsmod-release:last-child .vsmod-modpack-topic__mods > .btn")
      .hasAttribute("aria-controls", contentsId);
    await click(".vsmod-release:last-child .vsmod-modpack-topic__mods > .btn");
    assert.deepEqual(versions, ["1.0.0"], "reopening uses the loaded cards");
  });

  for (const prefix of ["", "/forum"]) {
    test(`links to MVL using the complete manifest URL with prefix '${prefix}'`, async function (assert) {
      setupURL(
        "https://cdn.example.com",
        `https://forum.example.com${prefix}`,
        prefix
      );
      this.outletArgs = {
        post: this.owner.lookup("service:store").createRecord("post", {
          id: 10,
          topic_id: 42,
          post_number: 1,
          cooked: "<p>Modpack description</p>",
          vsmod_modpack: {
            gameVersion: "1.22.7",
            modpackVersion: "1.0.0",
            modpackAuthors: [],
            mods: [{ modId: "example", version: "1.0.0" }],
          },
        }),
      };

      await render(
        <template>
          <VsmodModpackTopic @outletArgs={{this.outletArgs}} />
        </template>
      );

      const downloadPath = `${prefix}/moddb/modpacks/42/download.json?version=1.0.0`;
      const manifestPath = `${prefix}/moddb/modpacks/42/manifest.json?version=1.0.0`;
      const link = this.element.querySelector('a[href^="mvl:"]');
      assert.dom(link).hasText("One-click download");
      assert.dom(link).hasAttribute("title");
      assert
        .dom('a.raw-link[download="modpack.json"]')
        .hasAttribute("href", downloadPath);
      const uri = new URL(link.getAttribute("href"));
      assert.strictEqual(uri.hostname, "modpack");
      assert.strictEqual(uri.pathname, "/v1/import");
      assert.strictEqual(
        uri.searchParams.get("url"),
        `https://forum.example.com${manifestPath}`
      );
    });
  }
});
