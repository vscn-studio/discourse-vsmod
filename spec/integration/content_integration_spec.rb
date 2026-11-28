# frozen_string_literal: true

require "rails_helper"

RSpec.describe DiscourseVsmod::Content do
  it "cooks changelog markers as independent quote blocks for AI translation" do
    data =
      JSON.parse(
        File.read(File.expand_path("../fixtures/project.json", __dir__))
      )
    data["releases"][0][
      "changelog"
    ] = "<h2>Changes</h2><p>Fixed a bug.</p><blockquote><p>Nested quote</p></blockquote>"
    content = described_class.new(data)
    cooked = Nokogiri::HTML5.fragment(PrettyText.cook(content.raw))
    marker = cooked.at_css('blockquote > p > a[href$="#vsmod-changelog-101"]')
    expect(marker).to be_present
    block = marker.parent.parent
    expect(block.text).to include("Fixed a bug.", "Nested quote")
    expect(cooked.element_children.last.text).to eq("Official mod page")
  end

  it "sanitizes upstream HTML without generating user mentions" do
    data =
      JSON.parse(
        File.read(File.expand_path("../fixtures/project.json", __dir__))
      )
    data[
      "text"
    ] = '<p>Hello @system, mail@example.com.</p><p>&lt;span class="mention"&gt;@system&lt;/span&gt;</p><pre><code>@system</code></pre><a href="https://example.com/@system.zip?dl=1">Download @system</a><script>alert(1)</script><img src="https://example.com/image.png" onerror="alert(2)"><a href="javascript:alert(3)">bad link</a><iframe src="https://example.com"></iframe>'
    data["author"] = "@system"
    data["tags"] = ["@admins"]
    data["releases"][0][
      "changelog"
    ] = '<p onclick="alert(1)">Changes @system</p>'
    content = described_class.new(data)
    snapshot = content.snapshot
    html =
      snapshot["description_cooked"] +
        snapshot["releases"]
          .map { |release| release["changelog_cooked"] }
          .join + PrettyText.cook(content.raw)
    expect(html).not_to match(
      /<script|<iframe|onerror=|onclick=|href=["']javascript:/
    )
    doc = Nokogiri::HTML5.fragment(html)
    expect(doc.css(".mention, .mention-group")).to be_empty
    expect(doc.text).to include("@system", "bad link", "mail@example.com")
    expect(doc.at_css("code").text.strip).to eq("@system")
    expect(doc.css("a").map { |link| link["href"] }).to include(
      "https://example.com/@system.zip?dl=1"
    )
    expect(PostAnalyzer.new(content.raw, nil).raw_mentions).to eq([])
  end
end
