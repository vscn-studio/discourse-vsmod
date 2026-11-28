import { module, test } from "qunit";
import { i18n } from "discourse-i18n";
import { localizeMetadata } from "discourse/plugins/discourse-vsmod/discourse/lib/vsmod-localization";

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
});
