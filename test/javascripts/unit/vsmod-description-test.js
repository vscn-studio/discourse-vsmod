import { module, test } from "qunit";
import { topicContent } from "discourse/plugins/discourse-vsmod/discourse/lib/vsmod-description";

function cleanDescription(cooked, project) {
  return topicContent(cooked, project).cooked;
}

module("Unit | Vintage Story description cleanup", function (hooks) {
  hooks.beforeEach(function () {
    this.project = {
      official_url: "https://mods.vintagestory.at/show/mod/12034",
      releases: [
        { download_url: "https://cdn.example.com/example.zip?dl=example.zip" },
        { download_url: null },
      ],
    };
    this.footer = `<p><a href="${this.project.official_url}">官方模组页面</a></p>`;
    this.list =
      '<ul><li><a href="https://moddbcdn.vintagestory.at/example.zip?dl=example.zip">青霉素 — 1.33.1 — MXs生物化学.zip</a></li></ul>';
  });

  test("removes the legacy suffix across languages and CDN changes", function (assert) {
    for (const heading of [
      "下载文件",
      "Download files",
      "Dateien herunterladen",
    ]) {
      const cooked = `<p>翻译后的介绍</p><h2>${heading}</h2>${this.list}${this.footer}`;
      assert.strictEqual(
        cleanDescription(cooked, this.project),
        "<p>翻译后的介绍</p>"
      );
    }
  });

  test("removes legacy translated downloads after switching to the proxy route", function (assert) {
    this.project.releases[0] = {
      download_url: "https://cdn.example.com/download/501/example.zip",
      upstream_download_url:
        "https://moddbcdn.vintagestory.at/example.zip?dl=example.zip",
    };
    assert.strictEqual(
      cleanDescription(
        `<p>介绍译文</p><h2>下载文件</h2>${this.list}${this.footer}`,
        this.project
      ),
      "<p>介绍译文</p>"
    );
    this.project.description_cooked = `<h2>Downloads</h2>${this.list}`;
    const authored = `<h2>作者的下载说明</h2>${this.list}`;
    assert.strictEqual(
      cleanDescription(authored + this.footer, this.project),
      authored
    );
  });

  test("extracts translated changelogs by release ID and preserves authored quotes", function (assert) {
    this.project.releases[0].release_id = 101;
    const description =
      "<p>介绍译文</p><blockquote><p>作者引用</p></blockquote>";
    const logs = `<blockquote><p><a href="${this.project.official_url}#vsmod-changelog-101">更新日志</a></p><h2>更改</h2><p>修复错误</p></blockquote>`;
    const cooked = description + logs + this.footer;
    assert.strictEqual(cleanDescription(cooked, this.project), description);
    assert.strictEqual(
      topicContent(cooked, this.project).changelogs[101],
      "<h2>更改</h2><p>修复错误</p>"
    );
    assert.deepEqual(topicContent(description, this.project).changelogs, {});
    assert.strictEqual(
      cleanDescription(description + logs, this.project),
      description
    );
  });

  test("separates generated metadata from the translated introduction and identifies excerpts", function (assert) {
    for (const suffix of ["", "-excerpt"]) {
      const marker = `<p><a href="${this.project.official_url}#vsmod-description${suffix}">介绍</a></p>`;
      const result = topicContent(
        `<p>作者</p><p><img src="/logo.png"></p>${marker}<h2>正文</h2>${this.footer}`,
        this.project
      );
      assert.strictEqual(result.cooked, "<h2>正文</h2>");
      assert.strictEqual(result.excerpt, Boolean(suffix));
    }
  });

  test("removes the current source footer while keeping authored content", function (assert) {
    const authored = `<h2>自定义下载说明</h2>${this.list}<p>安装说明</p>`;
    assert.strictEqual(
      cleanDescription(authored + this.footer, this.project),
      authored
    );
  });

  test("keeps authored lists with unrelated URLs or extra instructions", function (assert) {
    for (const list of [
      '<ul><li><a href="https://example.com/guide">安装教程</a></li></ul>',
      this.list.replace("</li>", " 安装前先备份</li>"),
      this.list.replace("example.zip?dl=", "different.zip?dl="),
    ]) {
      const authored = `<h2>下载说明</h2>${list}`;
      assert.strictEqual(
        cleanDescription(authored + this.footer, this.project),
        authored
      );
    }
  });

  test("preserves an author's release list and removes only a generated duplicate", function (assert) {
    this.project.description_cooked = `<h2>Downloads</h2>${this.list}`;
    const translated = `<h2>作者的下载说明</h2>${this.list}`;
    assert.strictEqual(
      cleanDescription(translated + this.footer, this.project),
      translated
    );
    assert.strictEqual(
      cleanDescription(
        `${translated}<h2>下载文件</h2>${this.list}${this.footer}`,
        this.project
      ),
      translated
    );
  });

  test("keeps unrecognized footers and content without a generated suffix", function (assert) {
    for (const cooked of [
      "",
      "<p>介绍</p>",
      `<h2>下载文件</h2>${this.list}`,
      `${this.footer}<p>作者补充说明</p>`,
      this.footer.replace("12034", "42"),
      this.footer.replace("</p>", " 作者补充说明</p>"),
    ]) {
      assert.strictEqual(cleanDescription(cooked, this.project), cooked);
    }
    assert.strictEqual(cleanDescription(null, this.project), null);
  });
});
