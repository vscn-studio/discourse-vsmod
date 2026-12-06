# frozen_string_literal: true

require_relative "../unit_helper"

RSpec.describe DiscourseVsmod::Content, vsmod_unit: true do
  subject(:content) { described_class.new(data) }

  let(:data) { vsmod_fixture }

  it "retains multiple identifiers and release-specific install versions" do
    expect(content.snapshot["asset_id"]).to eq(12_034)
    expect(content.snapshot["api_mod_id"]).to eq(890)
    expect(content.snapshot["identifiers"]).to eq(%w[example exampletools])
    releases =
      content.snapshot["releases"].index_by { |release| release["release_id"] }
    expect(releases[101]["install_url"]).to eq(
      "vintagestorymodinstall://example@2.0.0-rc.1"
    )
    expect(releases[101]["prerelease"]).to eq(true)
    expect(releases[102]["install_url"]).to eq(
      "vintagestorymodinstall://exampletools@1.0.0"
    )
    expect(releases[103]["install_url"]).to be_nil
    expect(releases[103]["download_url"]).to end_with("manual.zip")
  end

  it "supports pages without any package identifiers" do
    data.delete("modidstrs")
    data["releases"].each { |release| release["modidstr"] = nil }
    expect(content.snapshot["identifiers"]).to eq([])
    expect(
      content.snapshot["releases"].map { |release| release["install_url"] }
    ).to all(be_nil)
    expect(
      content.snapshot["releases"].map { |release| release["download_url"] }
    ).to include(a_string_including("example.zip?dl=1"))
  end

  it "derives identifiers from releases when the detail endpoint omits modidstrs" do
    data.delete("modidstrs")
    expect(content.snapshot["identifiers"]).to eq(%w[example exampletools])
  end

  it "ignores counters but detects actual content and download changes" do
    original = content.digest
    changed = data.deep_dup
    changed["downloads"] += 1
    changed["comments"] += 1
    changed["releases"][0]["downloads"] += 1
    expect(described_class.new(changed).digest).to eq(original)
    changed["releases"][0][
      "mainfile"
    ] = "https://moddbcdn.vintagestory.at/replaced.zip"
    expect(described_class.new(changed).digest).not_to eq(original)
  end

  it "rewrites stored downloads at display time without changing the snapshot" do
    allow(SiteSetting).to receive(:vsmod_download_cdn_host).and_return(
      "cdn.example.com"
    )
    data["releases"][0][
      "mainfile"
    ] = "https://moddbcdn.vintagestory.at/files/example.zip?dl=1#download"

    original = content.snapshot.deep_dup
    release =
      described_class.for_display(content.snapshot)["releases"].find do |item|
        item["release_id"] == 101
      end
    expect(release["download_url"]).to eq(
      "https://cdn.example.com/download/501/example.zip"
    )
    expect(release["upstream_download_url"]).to eq(
      "https://moddbcdn.vintagestory.at/files/example.zip?dl=1#download"
    )
    expect(content.raw).not_to include("cdn.example.com/files/example.zip")
    expect(content.raw).to include(
      "https://mods.vintagestory.at/show/mod/12034"
    )
    expect(content.snapshot).to eq(original)

    allow(SiteSetting).to receive(:vsmod_download_cdn_host).and_return(
      "https://other.example.com:8443/"
    )
    expect(
      described_class.for_display(content.snapshot)["releases"].find do |item|
        item["release_id"] == 101
      end[
        "download_url"
      ]
    ).to eq("https://other.example.com:8443/download/501/example.zip")
    allow(SiteSetting).to receive(:vsmod_download_cdn_host).and_return("")
    expect(described_class.for_display(content.snapshot)).to eq(original)
  end

  it "keeps official download URLs when the CDN hostname is blank or invalid" do
    data["releases"][0][
      "mainfile"
    ] = "https://moddbcdn.vintagestory.at/files/example.zip?dl=1"

    allow(SiteSetting).to receive(:vsmod_download_cdn_host).and_return("")
    release =
      described_class.for_display(content.snapshot)["releases"].find do |item|
        item["release_id"] == 101
      end
    expect(release["download_url"]).to eq(
      "https://moddbcdn.vintagestory.at/files/example.zip?dl=1"
    )

    allow(SiteSetting).to receive(:vsmod_download_cdn_host).and_return(
      "https://cdn.example.com/files"
    )
    invalid_config_content = described_class.new(data)
    release =
      described_class.for_display(invalid_config_content.snapshot)[
        "releases"
      ].find { |item| item["release_id"] == 101 }
    expect(release["download_url"]).to eq(
      "https://moddbcdn.vintagestory.at/files/example.zip?dl=1"
    )

    allow(SiteSetting).to receive(:vsmod_download_cdn_host).and_return(
      "#{"a" * 64}.example.com"
    )
    release =
      described_class.for_display(described_class.new(data).snapshot)[
        "releases"
      ].find { |item| item["release_id"] == 101 }
    expect(release["download_url"]).to eq(
      "https://moddbcdn.vintagestory.at/files/example.zip?dl=1"
    )
  end

  it "keeps CDN changes out of the content digest" do
    official_digest = content.digest
    allow(SiteSetting).to receive(:vsmod_download_cdn_host).and_return(
      "cdn.example.com"
    )
    expect(described_class.new(data).digest).to eq(official_digest)
  end

  it "supports official download redirects and HTTP origins with ports" do
    allow(SiteSetting).to receive(:vsmod_download_cdn_host).and_return(
      "http://cdn.example.com:8080"
    )
    expect(
      described_class.download_url(
        "https://mods.vintagestory.at/download/101?dl=example.zip#file"
      )
    ).to eq("http://cdn.example.com:8080/download/101?dl=example.zip#file")
  end

  it "uses the file ID and an encoded filename for accelerated downloads" do
    allow(SiteSetting).to receive(:vsmod_download_cdn_host).and_return(
      "cdn.example.com"
    )
    expect(
      described_class.download_url(
        "https://moddbcdn.vintagestory.at/BetterRuinsv0.6.5_65e4f5d676eb6d687ca5bf3364bb5b39.zip?dl=BetterRuinsv0.6.5.zip",
        file_id: 141_066,
        filename: "BetterRuinsv0.6.5.zip"
      )
    ).to eq("https://cdn.example.com/download/141066/BetterRuinsv0.6.5.zip")
    data["releases"][0]["filename"] = "模组 test/#?.zip"
    release =
      described_class.for_display(content.snapshot)["releases"].find do |item|
        item["release_id"] == 101
      end
    expect(release["download_url"]).to eq(
      "https://cdn.example.com/download/501/%E6%A8%A1%E7%BB%84%20test%2F%23%3F.zip"
    )
  end

  it "keeps upstream downloads for old snapshots without file IDs" do
    allow(SiteSetting).to receive(:vsmod_download_cdn_host).and_return(
      "cdn.example.com"
    )
    original = content.snapshot.deep_dup
    original["releases"].each { |release| release.delete("file_id") }
    expect(described_class.for_display(original)).to eq(original)
    expect(
      described_class.download_url(
        "https://example.com/external.zip",
        file_id: 501
      )
    ).to eq("https://example.com/external.zip")
  end

  it "rejects invalid CDN origins" do
    url = "https://moddbcdn.vintagestory.at/example.zip"
    %w[
      https://user:pass@example.com
      https://example.com/path
      https://example.com?x=1
      https://example.com#file
      https://example.com:99999
      javascript:bad
      example.com.
    ].each do |origin|
      allow(SiteSetting).to receive(:vsmod_download_cdn_host).and_return(origin)
      expect(described_class.download_url(url)).to eq(url)
    end
  end

  it "includes identified changelog blocks in native post translation input" do
    expect(content.raw).to include("#vsmod-changelog-101)", "> New prerelease.")
    expect(
      content.snapshot["releases"].find do |release|
        release["release_id"] == 101
      end[
        "changelog_markdown"
      ]
    ).to eq("New prerelease.")
  end

  context "with Discourse AI translation enabled" do
    let(:settings) do
      double(
        default_locale: "en",
        max_post_length: 4000,
        ai_translation_enabled: true
      )
    end

    before do
      stub_const("DiscourseAi::Translation", Module.new)
      stub_const("DiscourseVsmod::Content::SiteSetting", settings)
      data["releases"][0]["changelog"] = "<p>#{"Release notes. " * 100}</p>"
    end

    it "uses the forum post budget when Discourse AI has no maximum post length setting" do
      raw = content.raw
      expect(raw).to include(
        "A project with two package identifiers.",
        "#vsmod-changelog-101"
      )
      expect(raw.length).to be <= settings.max_post_length
    end

    it "respects the optional AI length limit when adding release notes" do
      allow(settings).to receive(:ai_translation_max_post_length).and_return(
        1000
      )
      raw = content.raw
      expect(raw).to include("A project with two package identifiers.")
      expect(raw).not_to include("#vsmod-changelog-101")
      expect(raw.length).to be <= settings.ai_translation_max_post_length
    end
  end

  it "keeps complete snapshots when changelogs exceed the native post budget" do
    data["releases"][0]["changelog"] = "<p>#{"Changes. " * 5000}</p>"
    expect(content.raw.length).to be < SiteSetting.max_post_length
    expect(content.raw).not_to include("#vsmod-changelog-101")
    expect(
      content.snapshot["releases"].find do |release|
        release["release_id"] == 101
      end[
        "changelog_markdown"
      ].length
    ).to be > SiteSetting.max_post_length
  end

  it "truncates long descriptions while preserving the official page link" do
    data["text"] = "<p>#{"Long introduction. " * 3000}</p>"
    raw = content.raw
    expect(raw.length).to be < SiteSetting.max_post_length
    expect(raw).to include("show/mod/12034")
    expect(raw).not_to include("example.zip?dl=1")
  end

  it "resolves relative links against the official site" do
    expect(content.snapshot["description_markdown"]).to include(
      "https://mods.vintagestory.at/show/mod/42"
    )
  end

  it "keeps sections, tables, lists and the final paragraph of an editor-built page" do
    data["text"] = <<~HTML
      <header><img src="/logo.png"><p>Introduction</p></header>
      <section><h2>Project information</h2><table><tr><td>Maintainer</td><td>Studio</td></tr></table></section>
      <section><h2>Get involved</h2><ol><li><a href="/guide">Submit a translation</a></li></ol></section>
      <footer><p>Ongoing maintenance</p></footer>
    HTML
    expect(content.raw).to include(
      "## Project information",
      "| Maintainer | Studio |",
      "1. [Submit a translation](https://mods.vintagestory.at/guide)",
      "Ongoing maintenance"
    )
  end

  it "converts rich preformatted prose and preserves preformatted code and spoiler boundaries" do
    data["text"] = <<~HTML
      <pre>Stats for <a href="/fskills">fSkills</a>.<br><br></pre>
      <div class="spoiler"><div class="spoiler-toggle">Damage dealt</div><div class="spoiler-text"><strong>airborneDamage</strong> - while airborne</div></div>
      <pre><code>  return 2;</code></pre><pre>  aligned sample</pre>
    HTML
    markdown = content.snapshot["description_markdown"]
    expect(markdown).to start_with(
      "Stats for [fSkills](https://mods.vintagestory.at/fskills)."
    )
    expect(markdown).to include(
      "### Damage dealt\n\n**airborneDamage**",
      "```\n  return 2;\n```",
      "```\n  aligned sample\n```"
    )
  end

  it "keeps the entire description before spending remaining post space on logs" do
    allow(SiteSetting).to receive(:max_post_length).and_return(1500)
    data["text"] = "<p>#{"Introduction. " * 60}Final paragraph.</p>"
    data["releases"][0]["changelog"] = "<p>#{"Update. " * 90}</p>"
    expect(content.raw).to include("Final paragraph.")
    expect(content.raw).not_to include(
      "#vsmod-changelog-101",
      "#vsmod-description-excerpt"
    )
    expect(content.snapshot["releases"].first).to have_key("changelog_cooked")
  end

  it "keeps imported mentions inert without changing code, email or link destinations" do
    data["author"] = "@system"
    data["tags"] = ["@admins"]
    data["text"] = <<~HTML
      <p>Hello @system, mail@example.com.</p>
      <p>&lt;span class="mention"&gt;@system&lt;/span&gt;</p>
      <pre><code>@system</code></pre>
      <p><a href="https://example.com/@system.zip?dl=1">Download @system</a></p>
    HTML
    markdown = content.snapshot["description_markdown"]
    expect(markdown).to include("@<!-- -->system", "mail@example.com")
    expect(markdown).to include("```\n@system\n```", "&lt;span")
    expect(markdown).to include("https://example.com/@system.zip?dl=1")
    expect(content.raw).to include("@<!-- -->admins")
  end

  it "respects the configured title length even with a long page suffix" do
    allow(SiteSetting).to receive(:max_topic_title_length).and_return(10)
    expect(content.title.length).to be <= 10
  end

  it "uses the site language for shared posts regardless of the request language" do
    allow(SiteSetting).to receive(:default_locale).and_return("zh_CN")
    I18n.with_locale(:en) do
      expect(content.title).to eq("Example project · 模组库 #12034")
      expect(content.raw).to include("作者：ExampleAuthor", "[官方模组页面]")
      expect(content.raw).not_to include("## 下载文件")
    end

    allow(SiteSetting).to receive(:default_locale).and_return("en")
    I18n.with_locale(:zh_CN) do
      expect(content.title).to eq("Example project · ModDB #12034")
      expect(content.raw).to include(
        "Author: ExampleAuthor",
        "[Official mod page]"
      )
      expect(content.raw).not_to include("## Download files")
    end
  end

  it "detects a changed site language while keeping the upstream snapshot intact" do
    original_snapshot = content.snapshot.deep_dup
    original_digest = content.digest
    allow(SiteSetting).to receive(:default_locale).and_return("zh_CN")
    expect(content.digest).not_to eq(original_digest)
    expect(content.snapshot).to eq(original_snapshot)
  end

  it "localizes the fallback title for an unnamed project" do
    data["name"] = "\n "
    allow(SiteSetting).to receive(:default_locale).and_return("zh_CN")
    expect(content.title).to eq("未命名模组项目 · 模组库 #12034")
  end

  it "rejects unsafe protocols, credentials and invalid install identifiers" do
    %w[
      javascript:alert(1)
      data:text/html,bad
      https://user:pass@example.com/a
    ].each { |url| expect(described_class.safe_url(url)).to be_nil }
    expect(described_class.install_url("bad/identifier", "1.0.0")).to be_nil
    expect(described_class.install_url("example", "latest")).to be_nil
  end

  it "rejects malformed upstream arrays" do
    data["releases"] = ["unexpected"]
    expect { content.snapshot }.to raise_error(DiscourseVsmod::Api::Error)
  end
end
