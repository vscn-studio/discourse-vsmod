import { click, render } from "@ember/test-helpers";
import { module, test } from "qunit";
import { setupRenderingTest } from "discourse/tests/helpers/component-test";
import pretender, {
  parsePostData,
  response,
} from "discourse/tests/helpers/create-pretender";
import { i18n } from "discourse-i18n";
import VsmodSubscription from "discourse/plugins/discourse-vsmod/discourse/components/vsmod-subscription";
import initializer from "discourse/plugins/discourse-vsmod/discourse/initializers/vsmod";

module("Integration | Component | Mod subscription", function (hooks) {
  setupRenderingTest(hooks);

  hooks.beforeEach(function () {
    this.siteSettings.vsmod_enabled = true;
    initializer.initialize();
    this.topic = this.owner.lookup("service:store").createRecord("topic", {
      id: 1,
      vsmod_subscription: { asset_id: 41, level: 0 },
    });
    this.outletArgs = { topic: this.topic };
  });

  test("updates the button and native description after saving each level", async function (assert) {
    pretender.put("/moddb/projects/41/subscription.json", (request) => {
      const level = Number(parsePostData(request.requestBody).level);
      return response({ level });
    });

    await render(
      <template><VsmodSubscription @outletArgs={{this.outletArgs}} /></template>
    );

    for (const [level, label] of [
      [1, "follow_silent"],
      [2, "follow_notifications"],
      [3, "follow_email"],
      [0, "follow_none"],
    ]) {
      await click(".vsmod-subscription button");
      await click(
        `.notifications-tracking-content button[data-level-id="${level}"]`
      );
      assert.strictEqual(this.topic.vsmod_subscription.level, level);
      assert
        .dom(".vsmod-subscription .d-button-label")
        .hasText(i18n(`vsmod.${label}`));
      assert
        .dom(".vsmod-subscription .reason > .text")
        .hasText(i18n(`vsmod.${label}_description`));
    }
  });
});
