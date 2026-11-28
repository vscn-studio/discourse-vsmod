import { longDate } from "discourse/lib/formatter";
import { i18n } from "discourse-i18n";

// Upstream names are data. Translate known metadata at display time and keep
// new or custom values intact, including the IDs used by filters and links.
export function localizeMetadata(value, group) {
  const text = String(value ?? "");
  if (!text) {
    return text;
  }
  const key = text
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_+|_+$/g, "");
  return i18n(`vsmod.${group}.${key}`, { translatedFallback: text });
}

export function localizeDate(value) {
  return value ? longDate(value) : "";
}
