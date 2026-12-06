import { module, test } from "qunit";
import I18n, { i18n } from "discourse-i18n";
import {
  localizeMetadata,
  tagLabel,
  tagSearchUrl,
} from "discourse/plugins/discourse-vsmod/discourse/lib/vsmod-localization";

module("Unit | Vintage Story metadata localization", function () {
  test("matches official side values without changing their spelling upstream", function (assert) {
    for (const value of ["client", "Client", "CLIENT"]) {
      assert.strictEqual(
        localizeMetadata(value, "sides"),
        i18n("vsmod.sides.client")
      );
    }
    assert.strictEqual(
      localizeMetadata("both", "sides"),
      i18n("vsmod.sides.both")
    );
    assert.strictEqual(
      localizeMetadata("Universal", "sides"),
      i18n("vsmod.sides.universal")
    );
  });

  test("translates known tags and preserves new or custom upstream names", function (assert) {
    assert.strictEqual(
      localizeMetadata("Travel & Exploration", "tag_names"),
      i18n("vsmod.tag_names.travel_exploration")
    );
    for (const value of ["New Custom Tag", "自定义标签", "Custom %{name}"]) {
      assert.strictEqual(localizeMetadata(value, "tag_names"), value);
    }
    assert.strictEqual(localizeMetadata("future-side", "sides"), "future-side");
    assert.strictEqual(localizeMetadata(null, "sides"), "");
  });

  test("shares label fallbacks while keeping tag IDs and upstream names in search links", function (assert) {
    assert.strictEqual(
      tagLabel("Travel & Exploration", "AI label"),
      i18n("vsmod.tag_names.travel_exploration")
    );
    assert.strictEqual(tagLabel("New custom tag", "新标签"), "新标签");
    assert.strictEqual(
      tagSearchUrl({ id: "302", category: "mods" }),
      "/moddb?tags=302"
    );
    assert.strictEqual(
      tagSearchUrl({ id: "302", category: "modpacks" }),
      "/moddb?tags=302&category=modpacks"
    );
    assert.strictEqual(
      tagSearchUrl({ source: "Travel & Exploration", assetId: 41 }),
      "/moddb/tag?name=Travel+%26+Exploration&asset_id=41"
    );
  });

  test("uses the cached translation before falling back to the English dictionary", function (assert) {
    const locale = I18n.locale;
    try {
      I18n.locale = "fr_CA";
      assert.strictEqual(tagLabel("Utility", "Utilitaire"), "Utilitaire");
      assert.strictEqual(tagLabel("Utility"), "Utility");
    } finally {
      I18n.locale = locale;
    }
  });
});
