import { click, render } from "@ember/test-helpers";
import { module, test } from "qunit";
import { setupRenderingTest } from "discourse/tests/helpers/component-test";
import VsmodDownloadNotice from "discourse/plugins/discourse-vsmod/discourse/components/modal/vsmod-download-notice";

module("Integration | Component | Mod download notice", function (hooks) {
  setupRenderingTest(hooks);

  hooks.beforeEach(function () {
    this.model = {
      release: {
        filename: "example.zip",
        download_url: "https://cdn.example.com/download/41/example.zip",
      },
    };
  });

  test("sanitizes configured HTML and keeps the download URL on the continue link", async function (assert) {
    this.siteSettings.vsmod_download_notice_html =
      '<p>Download notice <strong>details</strong></p><img src="x" onerror="alert(1)"><script>alert(1)</script>';
    this.siteSettings.vsmod_download_support_url =
      "https://example.com/support";
    let closed = false;
    this.closeModal = () => (closed = true);
    await render(
      <template>
        <VsmodDownloadNotice
          @model={{this.model}}
          @closeModal={{this.closeModal}}
        />
      </template>
    );

    assert.dom(".vsmod-download-notice__filename").hasText("example.zip");
    assert
      .dom(".vsmod-download-notice__copy p")
      .hasText("Download notice details");
    assert.dom(".vsmod-download-notice__copy script").doesNotExist();
    assert.dom(".vsmod-download-notice__copy [onerror]").doesNotExist();
    assert
      .dom(".vsmod-download-notice__support")
      .hasAttribute("href", "https://example.com/support");
    assert
      .dom(".vsmod-download-notice .d-modal__footer a.btn-primary")
      .hasAttribute("href", this.model.release.download_url);
    await click(".vsmod-download-notice .d-modal__footer .btn-flat");
    assert.true(closed);
  });

  test("hides invalid support links", async function (assert) {
    this.closeModal = () => {};
    for (const url of [
      "",
      "ftp://example.com/",
      "https://user:password@example.com/",
    ]) {
      this.siteSettings.vsmod_download_support_url = url;
      await render(
        <template>
          <VsmodDownloadNotice
            @model={{this.model}}
            @closeModal={{this.closeModal}}
          />
        </template>
      );
      assert.dom(".vsmod-download-notice__support").doesNotExist();
    }
  });
});
