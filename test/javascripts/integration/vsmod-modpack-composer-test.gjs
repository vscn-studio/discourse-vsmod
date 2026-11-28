import EmberObject from "@ember/object";
import {
  click,
  fillIn,
  render,
  triggerEvent,
  waitUntil,
} from "@ember/test-helpers";
import { module, test } from "qunit";
import ModalContainer from "discourse/components/modal-container";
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

  test("adds a pinned mod in a modal and removes it from the expandable list", async function (assert) {
    pretender.get("/moddb/modpacks/mods/details.json", () =>
      response({ mods: [{ modId: "existing", version: "1.0.0" }] })
    );
    pretender.get("/moddb/modpacks/mods.json", () =>
      response({ mods: [{ assetid: 123, name: "Example mod" }] })
    );
    pretender.get("/moddb/modpacks/mods/123/releases.json", () =>
      response({ releases: [{ modId: "example", version: "2.0.0" }] })
    );
    await render(
      <template>
        <VsmodModpackComposer @outletArgs={{this.outletArgs}} />
        <ModalContainer />
      </template>
    );
    assert.dom(".vsmod-modpack-editor__mods").doesNotExist();
    assert.dom(".vsmod-modpack-editor__project").doesNotExist();
    await click(".vsmod-modpack-editor__add");
    assert.dom(".vsmod-modpack-add-mod").exists();
    assert.dom(".vsmod-modpack-add-mod__submit").isDisabled();
    const project = selectKit(".vsmod-modpack-editor__project");
    await project.expand();
    await project.fillInFilter("example");
    await project.selectRowByValue(123);
    const version = selectKit(".vsmod-modpack-editor__version");
    await version.expand();
    await version.selectRowByValue("example@2.0.0");
    await click(".vsmod-modpack-add-mod__submit");
    assert.dom(".vsmod-modpack-add-mod").doesNotExist();
    assert
      .dom(".vsmod-modpack-editor__mods li:last-child strong")
      .hasText("Example mod");
    assert
      .dom(".vsmod-modpack-editor__mods li:last-child span")
      .hasText("2.0.0");
    assert.dom(".vsmod-modpack-editor__delete-mod .d-icon-trash-can").exists();
    assert.deepEqual(JSON.parse(this.model.vsmodManifest).releases[0].mods, [
      { modId: "existing", version: "1.0.0" },
      { modId: "example", version: "2.0.0" },
    ]);
    await click(".vsmod-modpack-editor__mods li:last-child .btn");
    assert.dom(".vsmod-modpack-editor__mods li").exists({ count: 1 });
    await click(".vsmod-modpack-editor__toggle");
    assert.dom(".vsmod-modpack-editor__mods").doesNotExist();
  });

  test("cancels without changes and adds mods only to the selected release", async function (assert) {
    pretender.get("/moddb/modpacks/mods.json", () =>
      response({ mods: [{ assetid: 123, name: "Existing mod" }] })
    );
    pretender.get("/moddb/modpacks/mods/123/releases.json", () =>
      response({ releases: [{ modId: "existing", version: "2.0.0" }] })
    );
    await render(
      <template>
        <VsmodModpackComposer @outletArgs={{this.outletArgs}} />
        <ModalContainer />
      </template>
    );
    await click(".vsmod-modpack-composer__toolbar .btn:last-child");
    const before = this.model.vsmodManifest;
    await click(".vsmod-modpack-editor:last-child .vsmod-modpack-editor__add");
    await click(".vsmod-modpack-add-mod .modal-close");
    assert.strictEqual(this.model.vsmodManifest, before);

    await click(".vsmod-modpack-editor:last-child .vsmod-modpack-editor__add");
    const project = selectKit(".vsmod-modpack-editor__project");
    await project.expand();
    await project.selectRowByValue(123);
    const version = selectKit(".vsmod-modpack-editor__version");
    await version.expand();
    await version.selectRowByValue("existing@2.0.0");
    await click(".vsmod-modpack-add-mod__submit");
    const releases = JSON.parse(this.model.vsmodManifest).releases;
    assert.deepEqual(releases[0].mods, []);
    assert.deepEqual(releases[1].mods, [
      { modId: "existing", version: "2.0.0" },
    ]);
  });

  test("imports a manifest into an independent release with staged version settings", async function (assert) {
    pretender.post("/moddb/modpacks/import.json", (request) => {
      const input = JSON.parse(parsePostData(request.requestBody).manifest);
      return response({ mods: input.mods, gameVersion: input.gameVersion });
    });
    await render(
      <template>
        <VsmodModpackComposer @outletArgs={{this.outletArgs}} />
        <ModalContainer />
      </template>
    );
    await click(".vsmod-modpack-composer__toolbar .btn:last-child");
    assert.dom(".vsmod-modpack-editor").exists({ count: 2 });
    await click(
      ".vsmod-modpack-editor:first-child .vsmod-modpack-editor__settings"
    );
    await fillIn(
      ".vsmod-modpack-settings__versions label:first-child input",
      "2.0.0"
    );
    const input = this.element.querySelector(
      ".vsmod-modpack-settings input[accept='.json,application/json']"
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
    await waitUntil(() =>
      this.element
        .querySelector(".vsmod-modpack-settings [role=status]")
        ?.textContent.includes("modpack.json")
    );
    assert.deepEqual(JSON.parse(this.model.vsmodManifest).releases[0].mods, []);
    await click(".vsmod-modpack-settings__save");
    const releases = JSON.parse(this.model.vsmodManifest).releases;
    assert.deepEqual(releases[0], {
      gameVersion: "1.0.0",
      modpackVersion: "2.0.0",
      mods: [{ modId: "imported", version: "3.0.0" }],
    });
    assert.deepEqual(releases[1].mods, [
      { modId: "existing", version: "1.0.0" },
    ]);
    assert.strictEqual(this.model.title, "Pack title");
    assert.strictEqual(this.model.reply, "Pack introduction");
    assert.dom(".vsmod-modpack-editor__mods").doesNotExist();
    await click(
      ".vsmod-modpack-editor:first-child .vsmod-modpack-editor__toggle"
    );
    assert.dom(".vsmod-modpack-editor__mods strong").hasText("imported");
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
        <ModalContainer />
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
    await click(".vsmod-modpack-editor__settings");
    await fillIn(
      ".vsmod-modpack-settings__versions label:first-child input",
      "5.1.0"
    );
    await click(".vsmod-modpack-settings__save");
    await click(".vsmod-modpack-editor__toggle");
    assert.dom(".vsmod-modpack-editor__mods strong").hasText("another");
    assert.dom(".vsmod-modpack-editor__mods span").hasText("4.0.0");
    assert.strictEqual(
      JSON.parse(nextModel.vsmodManifest).releases[0].modpackVersion,
      "5.1.0"
    );
    assert.strictEqual(
      JSON.parse(this.model.vsmodManifest).releases[0].modpackVersion,
      "1.0.0"
    );
  });

  test("uploads version resources, reuses an icon and leaves cancelled changes out", async function (assert) {
    let uploadId = 10;
    pretender.post("/moddb/modpacks/uploads.json", () => {
      uploadId++;
      return response({
        id: uploadId,
        url: `/uploads/${uploadId}.png`,
        name: "icon.png",
      });
    });
    await render(
      <template>
        <VsmodModpackComposer @outletArgs={{this.outletArgs}} />
        <ModalContainer />
      </template>
    );
    await click(".vsmod-modpack-editor__settings");
    const icon = this.element.querySelector(
      ".vsmod-modpack-settings__icon input[type=file]"
    );
    Object.defineProperty(icon, "files", {
      configurable: true,
      value: [new File(["image"], "icon.png", { type: "image/png" })],
    });
    await triggerEvent(icon, "change");
    await waitUntil(() =>
      this.element.querySelector(".vsmod-modpack-settings__icon img")
    );
    const files = this.element.querySelector(
      ".vsmod-modpack-settings input[multiple]"
    );
    Object.defineProperty(files, "files", {
      configurable: true,
      value: [
        new File(["{}"], "one.json"),
        new File(["enabled=true"], "two.cfg"),
      ],
    });
    await triggerEvent(files, "change");
    await waitUntil(
      () =>
        this.element.querySelectorAll(".vsmod-modpack-settings__configs li")
          .length === 2
    );
    await fillIn(
      ".vsmod-modpack-settings__configs li:first-child input",
      "example/one.json"
    );
    await click(".vsmod-modpack-settings__save");
    const first = JSON.parse(this.model.vsmodManifest).releases[0];
    assert.strictEqual(first.iconUploadId, 11);
    assert.deepEqual(first.modConfigs, [
      { path: "example/one.json", uploadId: 12 },
      { path: "two.cfg", uploadId: 13 },
    ]);
    await click(".vsmod-modpack-composer__toolbar .btn:last-child");
    await click(
      ".vsmod-modpack-editor:first-child .vsmod-modpack-editor__settings"
    );
    assert.dom(".vsmod-modpack-settings__icon option[value='11']").exists();
    await fillIn(
      ".vsmod-modpack-settings__versions label:first-child input",
      "2.0.0"
    );
    await click(".vsmod-modpack-settings__save");
    const releases = JSON.parse(this.model.vsmodManifest).releases;
    assert.strictEqual(releases[0].iconUploadId, 11);
    assert.strictEqual(releases[0].modConfigs, undefined);
    assert.deepEqual(releases[1], first);
    const before = this.model.vsmodManifest;
    await click(
      ".vsmod-modpack-editor:last-child .vsmod-modpack-editor__settings"
    );
    await click(".vsmod-modpack-settings__configs li:first-child .btn");
    await click(".vsmod-modpack-settings .modal-close");
    assert.strictEqual(this.model.vsmodManifest, before);
  });
});
