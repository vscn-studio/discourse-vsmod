import { click, render, settled } from "@ember/test-helpers";
import { module, test } from "qunit";
import { setupRenderingTest } from "discourse/tests/helpers/component-test";
import pretender, {
  parsePostData,
  response,
} from "discourse/tests/helpers/create-pretender";
import selectKit from "discourse/tests/helpers/select-kit-helper";
import VsmodDownloadNotice from "discourse/plugins/discourse-vsmod/discourse/components/modal/vsmod-download-notice";
import VsmodTopic from "discourse/plugins/discourse-vsmod/discourse/components/vsmod-topic";

module("Integration | Component | Vintage Story mod topic", function (hooks) {
  setupRenderingTest(hooks);

  hooks.beforeEach(function () {
    const store = this.owner.lookup("service:store");
    const topic = store.createRecord("topic", { id: 1 });
    const release = {
      game_versions: ["1.21.0"],
      game_versions_text: "1.21.0",
      version: "1.0.0",
      filename: "example.zip",
      download_url: "https://moddbcdn.vintagestory.at/example.zip",
      created: "2026-11-20",
      downloads: 1,
    };
    this.project = {
      asset_id: 12034,
      api_mod_id: 890,
      author: "ExampleAuthor",
      tags: ["Utility"],
      identifiers: ["example", "tools"],
      identifiers_text: "example, tools",
      screenshots: [],
      description_cooked: "<p>Official project description</p>",
      external_links: [],
      downloads: 100,
      comments: 5,
      official_url: "https://mods.vintagestory.at/show/mod/12034",
      source_available: true,
      releases: [
        {
          ...release,
          release_id: 1,
          identifier: "example",
          version: "2.0.0-rc.1",
          prerelease: true,
          install_url: "vintagestorymodinstall://example@2.0.0-rc.1",
        },
        {
          ...release,
          release_id: 2,
          identifier: "tools",
          install_url: "vintagestorymodinstall://tools@1.0.0",
        },
        { ...release, release_id: 3, identifier: null, install_url: null },
        {
          ...release,
          release_id: 4,
          identifier: null,
          version: "0.9.0",
          filename: "another.zip",
          install_url: null,
        },
        {
          ...release,
          release_id: 5,
          identifier: "metadata-only",
          download_url: null,
          install_url: null,
        },
        {
          ...release,
          identifier: null,
          filename: "no-id-a.zip",
          download_url: "https://moddbcdn.vintagestory.at/no-id-a.zip",
          install_url: null,
        },
        {
          ...release,
          identifier: null,
          filename: "no-id-b.zip",
          download_url: "https://moddbcdn.vintagestory.at/no-id-b.zip",
          install_url: null,
        },
      ],
    };
    this.post = store.createRecord("post", {
      id: 10,
      post_number: 1,
      is_localized: true,
      topic,
      vsmod: this.project,
      cooked: "<p>Translated project description</p>",
    });
    this.outletArgs = { post: this.post };
  });

  test("renders one project with independent install links and an identifier-less download", async function (assert) {
    await render(
      <template><VsmodTopic @outletArgs={{this.outletArgs}} /></template>
    );
    assert
      .dom('.vsmod-topic a[href^="vintagestorymodinstall:"]')
      .exists({ count: 2 });
    assert
      .dom('.vsmod-topic a[href="vintagestorymodinstall://example@2.0.0-rc.1"]')
      .exists();
    assert
      .dom('.vsmod-topic a[href="vintagestorymodinstall://tools@1.0.0"]')
      .exists();
    assert
      .dom('.vsmod-topic__downloads a[href^="https:"]')
      .exists({ count: 6 });
    assert.dom(".vsmod-topic__downloads .vsmod-topic__download").exists({
      count: 6,
    });
    assert
      .dom(".vsmod-topic__download:first-of-type")
      .containsText("example 2.0.0-rc.1");
    assert
      .dom('.vsmod-topic a[href="https://mods.vintagestory.at/show/mod/12034"]')
      .exists();
    assert.dom("dd.vsmod-topic__author").hasText("ExampleAuthor");
    assert.dom(".vsmod-topic__identifiers code").exists({ count: 2 });
    assert
      .dom(".vsmod-topic__tags a")
      .hasAttribute("href", "/moddb/tag?name=Utility&asset_id=12034");
    assert
      .dom(".vsmod-topic__description > details:first-child")
      .doesNotHaveAttribute("open");
    await click(".vsmod-original > summary");
    assert
      .dom(".vsmod-original .cooked")
      .hasText("Official project description");
    assert
      .dom(".vsmod-topic__description > .cooked")
      .hasText("Translated project description");
    assert
      .dom(".vsmod-topic__description > .cooked")
      .doesNotContainText("Official project description");
    await click('.vsmod-topic__tabs input[value="files"]');
    assert.dom(".vsmod-release").exists({ count: 7 });
    assert
      .dom(".vsmod-release:nth-child(5) .vsmod-release__title")
      .hasText("metadata-only 1.0.0");
    assert
      .dom(".vsmod-release:nth-child(6) .vsmod-release__name")
      .hasText("no-id-a.zip");
    assert
      .dom(".vsmod-release:nth-child(7) .vsmod-release__name")
      .hasText("no-id-b.zip");
  });

  test("cleans legacy suffixes and follows AI translation changes", async function (assert) {
    const suffix = `<h2>下载文件</h2><ul><li><a href="${this.project.releases[0].download_url}">青霉素 — 1.33.1 — example.zip</a></li></ul><p><a href="${this.project.official_url}">官方模组页面</a></p>`;
    this.post.set("cooked", `<p>翻译后的模组介绍</p>${suffix}`);
    await render(
      <template><VsmodTopic @outletArgs={{this.outletArgs}} /></template>
    );
    assert
      .dom(".vsmod-topic__description > .cooked")
      .hasText("翻译后的模组介绍");
    assert.dom(".vsmod-topic__description > .cooked a").doesNotExist();
    assert.dom(".vsmod-topic__downloads a").exists();
    assert.strictEqual(this.post.cooked, `<p>翻译后的模组介绍</p>${suffix}`);

    this.post.set("is_localized", false);
    this.post.set("cooked", `<p>Original description</p>${suffix}`);
    await settled();
    assert
      .dom(".vsmod-topic__description > .cooked")
      .hasText("Official project description");
    assert.dom(".vsmod-original").doesNotExist();
    this.post.set("is_localized", true);

    this.post.set("cooked", "<p>更新后的译文</p>");
    await settled();
    assert.dom(".vsmod-topic__description > .cooked").hasText("更新后的译文");
  });

  test("filters versions with select-kit, retains the selection across tabs and resets pagination", async function (assert) {
    const release = this.project.releases[0];
    this.project.releases = Array.from({ length: 25 }, (_, index) => {
      const version = index < 5 ? "1.22.7" : "1.21.0";
      return {
        ...release,
        release_id: index + 1,
        game_versions: [version],
        game_versions_text: version,
      };
    });
    await render(
      <template><VsmodTopic @outletArgs={{this.outletArgs}} /></template>
    );
    await click('.vsmod-topic__tabs input[value="files"]');
    assert.dom(".vsmod-release").exists({ count: 20 });
    await click(".vsmod-topic > button");
    assert.dom(".vsmod-release").exists({ count: 25 });

    const versions = selectKit("#vsmod-version-12034");
    await versions.expand();
    await versions.selectRowByValue("1.22.7");
    assert.dom(".vsmod-release").exists({ count: 5 });
    assert.dom(".vsmod-topic > button").doesNotExist();

    await click('.vsmod-topic__tabs input[value="description"]');
    assert
      .dom(".vsmod-topic__download .vsmod-release__compatibility")
      .containsText("1.22.7");
    await click('.vsmod-topic__tabs input[value="files"]');
    assert.strictEqual(versions.header().value(), "1.22.7");

    await click("#vsmod-version-12034 .btn-clear");
    assert.strictEqual(versions.header().value(), null);
    assert.dom(".vsmod-release").exists({ count: 20 });
    assert.dom(".vsmod-topic > button").exists();
  });

  test("switches changelog language with the post and falls back for older translations", async function (assert) {
    this.project.releases[0].changelog_cooked = "<p>Original changes</p>";
    const block = `<blockquote><p><a href="${this.project.official_url}#vsmod-changelog-1">更新日志</a></p><p>已修复问题</p></blockquote>`;
    this.post.set("cooked", `<p>介绍译文</p>${block}`);
    await render(
      <template><VsmodTopic @outletArgs={{this.outletArgs}} /></template>
    );
    assert.dom(".vsmod-topic__description > .cooked").hasText("介绍译文");
    await click('.vsmod-topic__tabs input[value="files"]');
    assert.dom(".vsmod-release__changelog > .cooked").hasText("已修复问题");
    assert
      .dom(".vsmod-release__changelog .vsmod-original")
      .doesNotHaveAttribute("open");
    assert
      .dom(".vsmod-release__changelog .vsmod-original .cooked")
      .hasText("Original changes");
    this.post.set("cooked", "<p>Older translation</p>");
    await settled();
    assert
      .dom(".vsmod-release__changelog > .cooked")
      .hasText("Original changes");
    assert.dom(".vsmod-release__changelog .vsmod-original").doesNotExist();
  });

  test("shows the full snapshot for excerpts and obsolete translations", async function (assert) {
    const marker = `<p><a href="${this.project.official_url}#vsmod-description-excerpt">介绍</a></p>`;
    this.post.set("cooked", `${marker}<p>节选…</p>`);
    await render(
      <template><VsmodTopic @outletArgs={{this.outletArgs}} /></template>
    );
    assert
      .dom(".vsmod-topic__description > .cooked")
      .hasText("Official project description");
    this.post.setProperties({
      cooked: "<p>Old translation</p>",
      localization_outdated: true,
    });
    await settled();
    assert
      .dom(".vsmod-topic__description > .cooked")
      .hasText("Official project description");
  });

  test("translates a single missing changelog and keeps its original collapsed above it", async function (assert) {
    this.project.releases[0].changelog_cooked = "<p>Original changes</p>";
    this.project.translation = {
      locale: "zh_CN",
      can_request: true,
      parts: { 1: { digest: "saved-release", cooked: null } },
    };
    pretender.post("/moddb/projects/12034/translation.json", (request) => {
      const { part, digest } = parsePostData(request.requestBody);
      assert.strictEqual(part, "1");
      assert.strictEqual(digest, "saved-release");
      return response({ cooked: "<p>已修复问题</p>" });
    });
    await render(
      <template><VsmodTopic @outletArgs={{this.outletArgs}} /></template>
    );
    await click('.vsmod-topic__tabs input[value="files"]');
    await click(".vsmod-release__changelog > summary");
    assert
      .dom(".vsmod-release__changelog > .cooked")
      .hasText("Original changes");
    await click(".vsmod-release__changelog > button");
    assert.dom(".vsmod-release__changelog > .cooked").hasText("已修复问题");
    assert
      .dom(".vsmod-release__changelog .vsmod-original")
      .doesNotHaveAttribute("open");
    assert
      .dom(".vsmod-release__changelog .vsmod-original .cooked")
      .hasText("Original changes");
    assert.dom(".vsmod-release__changelog > button").doesNotExist();
  });

  test("keeps history and discussion but disables downloads for a missing official project", async function (assert) {
    this.project.source_available = false;
    await render(
      <template><VsmodTopic @outletArgs={{this.outletArgs}} /></template>
    );
    assert.dom(".vsmod-topic__notice").exists();
    assert.dom(".vsmod-topic__comments-hint").exists();
    assert
      .dom('.vsmod-topic a[href^="vintagestorymodinstall:"]')
      .doesNotExist();
    await click('.vsmod-topic__tabs input[value="files"]');
    assert.dom(".vsmod-release").exists({ count: 7 });
    assert.dom(".vsmod-release a").doesNotExist();
  });

  test("only replaces an accessible managed first post", function (assert) {
    assert.true(
      VsmodTopic.shouldRender({ post: { post_number: 1, vsmod: {} } })
    );
    assert.false(
      VsmodTopic.shouldRender({ post: { post_number: 2, vsmod: {} } })
    );
    assert.false(VsmodTopic.shouldRender({ post: { post_number: 1 } }));
    assert.false(
      VsmodTopic.shouldRender({
        post: { post_number: 1, vsmod: {}, hidden: true },
      })
    );
  });

  test("opens a CDN confirmation from both the latest download and file history", async function (assert) {
    const release = this.project.releases[0];
    release.upstream_download_url = release.download_url;
    release.download_url = "https://cdn.example.com/download/41/example.zip";
    await render(
      <template><VsmodTopic @outletArgs={{this.outletArgs}} /></template>
    );
    const modal = this.owner.lookup("service:modal");

    await click(".vsmod-topic__download a.btn-primary");
    assert.strictEqual(modal.activeModal.component, VsmodDownloadNotice);
    assert.strictEqual(
      modal.activeModal.opts.model.release.download_url,
      release.download_url
    );
    modal.close();

    await click('.vsmod-topic__tabs input[value="files"]');
    await click(".vsmod-release a.btn-primary");
    assert.strictEqual(modal.activeModal.component, VsmodDownloadNotice);
    assert.strictEqual(
      modal.activeModal.opts.model.release.download_url,
      release.download_url
    );
    modal.close();
  });
});
