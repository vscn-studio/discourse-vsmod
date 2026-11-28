import { click, fillIn, render } from "@ember/test-helpers";
import { module, test } from "qunit";
import { setupRenderingTest } from "discourse/tests/helpers/component-test";
import pretender, { response } from "discourse/tests/helpers/create-pretender";
import { i18n } from "discourse-i18n";
import VsmodEmailTest from "discourse/plugins/discourse-vsmod/discourse/components/vsmod-test-email-form";

module("Integration | Component | Mod test email", function (hooks) {
  setupRenderingTest(hooks);

  test("shows the failed stage and working administrator log paths", async function (assert) {
    const token = "a".repeat(32);
    pretender.post("/moddb/admin/test-email.json", () => response({ token }));
    pretender.get(`/moddb/admin/test-email/${token}.json`, () =>
      response({
        status: "failed",
        stage: "translation",
        error_class: "ExampleError",
      })
    );
    this.closeModal = () => {};
    await render(
      <template><VsmodEmailTest @closeModal={{this.closeModal}} /></template>
    );
    await fillIn("#vsmod-test-email", "test@example.com");
    await click(".vsmod-email-test button[type='submit']");

    assert.dom(".vsmod-email-test [role='status']").hasText(
      i18n("vsmod.test_email_failed_detail", {
        stage: i18n("vsmod.test_email_stages.translation"),
        error: "ExampleError",
      })
    );
    for (const path of ["/logs", "/admin/email-logs", "/sidekiq"]) {
      assert.dom(`.vsmod-email-test__logs a[href='${path}']`).exists();
    }
    assert.dom(".vsmod-email-test button[type='submit']").isNotDisabled();
  });
});
