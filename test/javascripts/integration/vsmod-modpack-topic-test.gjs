import { render } from "@ember/test-helpers";
import { module, test } from "qunit";
import { restoreBaseUri, setupURL } from "discourse/lib/get-url";
import { setupRenderingTest } from "discourse/tests/helpers/component-test";
import VsmodModpackTopic from "discourse/plugins/discourse-vsmod/discourse/components/vsmod-modpack-topic";

module("Integration | Component | Modpack download", function (hooks) {
  setupRenderingTest(hooks);

  hooks.afterEach(() => restoreBaseUri());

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

      const downloadPath = `${prefix}/moddb/modpacks/42/download`;
      const link = this.element.querySelector('a[href^="mvl:"]');
      assert.dom(link).hasText("One-click download");
      assert.dom(link).hasAttribute("title");
      assert
        .dom('a[href$="/moddb/modpacks/42/download"]')
        .hasAttribute("href", downloadPath);
      const uri = new URL(link.getAttribute("href"));
      assert.strictEqual(uri.hostname, "modpack");
      assert.strictEqual(uri.pathname, "/v1/import");
      assert.strictEqual(
        uri.searchParams.get("url"),
        `https://forum.example.com${downloadPath}`
      );
    });
  }
});
