import EmberObject from "@ember/object";
import { click, fillIn, render, triggerEvent } from "@ember/test-helpers";
import { module, test } from "qunit";
import { setupRenderingTest } from "discourse/tests/helpers/component-test";
import pretender, {
  parsePostData,
  response,
} from "discourse/tests/helpers/create-pretender";
import selectKit from "discourse/tests/helpers/select-kit-helper";
import VsmodModpackComposer from "discourse/plugins/discourse-vsmod/discourse/components/vsmod-modpack-composer";

module("Integration | Component | Modpack composer", function (hooks) {
  setupRenderingTest(hooks);

  hooks.beforeEach(function () {
    this.model = EmberObject.create({
      title: "Pack title",
      reply: "Pack introduction",
      vsmodManifest: JSON.stringify({
        releases: [
          {
            gameVersion: "1.22.7",
            modpackVersion: "1.0.0",
            mods: [{ modId: "existing", version: "1.0.0" }],
          },
        ],
      }),
    });
    this.outletArgs = { model: this.model };
  });

  test("searches a project, selects a pinned version and removes its tag", async function (assert) {
    pretender.get("/moddb/modpacks/mods.json", () =>
      response({ mods: [{ assetid: 123, name: "Example mod" }] })
    );
    pretender.get("/moddb/modpacks/mods/123/releases.json", () =>
      response({ releases: [{ modId: "example", version: "2.0.0" }] })
    );
    await render(
      <template>
        <VsmodModpackComposer @outletArgs={{this.outletArgs}} />
      </template>
    );
    const project = selectKit(".vsmod-modpack-editor__project");
    await project.expand();
    await project.fillInFilter("example");
    await project.selectRowByValue(123);
    const version = selectKit(".vsmod-modpack-editor__version");
    await version.expand();
    await version.selectRowByValue("example@2.0.0");
    await click(".vsmod-modpack-editor__selector > .btn");
    assert
      .dom(".vsmod-modpack-editor__mods li:last-child")
      .includesText("example@2.0.0");
    assert.deepEqual(JSON.parse(this.model.vsmodManifest).releases[0].mods, [
      { modId: "existing", version: "1.0.0" },
      { modId: "example", version: "2.0.0" },
    ]);
    await click(".vsmod-modpack-editor__mods li:last-child .btn");
    assert.dom(".vsmod-modpack-editor__mods li").exists({ count: 1 });
  });

  test("adds an independent release and imports only that row's mods", async function (assert) {
    pretender.post("/moddb/modpacks/import.json", (request) => {
      const input = JSON.parse(parsePostData(request.requestBody).manifest);
      return response({ mods: input.mods });
    });
    await render(
      <template>
        <VsmodModpackComposer @outletArgs={{this.outletArgs}} />
      </template>
    );
    await click(".vsmod-modpack-composer__toolbar .btn:last-child");
    assert.dom(".vsmod-modpack-editor").exists({ count: 2 });
    await fillIn(
      ".vsmod-modpack-editor:first-child .vsmod-modpack-editor__header label:nth-child(2) input",
      "2.0.0"
    );
    const input = this.element.querySelector(
      ".vsmod-modpack-editor:first-child input[type='file']"
    );
    Object.defineProperty(input, "files", {
      value: [
        new File(
          [
            JSON.stringify({
              modpackName: "Imported title",
              gameVersion: "1.0.0",
              mods: [{ modId: "imported", version: "3.0.0" }],
            }),
          ],
          "modpack.json",
          { type: "application/json" }
        ),
      ],
      configurable: true,
    });
    await triggerEvent(input, "change");
    const releases = JSON.parse(this.model.vsmodManifest).releases;
    assert.deepEqual(releases[0], {
      gameVersion: "1.22.7",
      modpackVersion: "2.0.0",
      mods: [{ modId: "imported", version: "3.0.0" }],
    });
    assert.deepEqual(releases[1].mods, [
      { modId: "existing", version: "1.0.0" },
    ]);
    assert.strictEqual(this.model.title, "Pack title");
    assert.strictEqual(this.model.reply, "Pack introduction");
    await click(
      ".vsmod-modpack-editor:first-child .vsmod-modpack-editor__remove"
    );
    assert.strictEqual(JSON.parse(this.model.vsmodManifest).releases.length, 1);
    assert.dom(".vsmod-modpack-editor__remove").isDisabled();
  });

  test("resets release rows when the composer switches to another topic", async function (assert) {
    await render(
      <template>
        <VsmodModpackComposer @outletArgs={{this.outletArgs}} />
      </template>
    );
    const nextModel = EmberObject.create({
      vsmodManifest: JSON.stringify({
        gameVersion: "1.21.0",
        modpackVersion: "5.0.0",
        mods: [{ modId: "another", version: "4.0.0" }],
      }),
    });
    this.set("outletArgs", { model: nextModel });
    await fillIn(
      ".vsmod-modpack-editor__header label:nth-child(2) input",
      "5.1.0"
    );
    assert.dom(".vsmod-modpack-editor__mods").includesText("another@4.0.0");
    assert.strictEqual(
      JSON.parse(nextModel.vsmodManifest).releases[0].modpackVersion,
      "5.1.0"
    );
    assert.strictEqual(
      JSON.parse(this.model.vsmodManifest).releases[0].modpackVersion,
      "1.0.0"
    );
  });
});
