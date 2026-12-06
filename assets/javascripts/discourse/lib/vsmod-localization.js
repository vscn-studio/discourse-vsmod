import { longDate } from "discourse/lib/formatter";
import getURL from "discourse/lib/get-url";
import I18n, { i18n } from "discourse-i18n";

// Upstream names are data. Translate known metadata at display time and keep
// new or custom values intact, including the IDs used by filters and links.
export function localizeMetadata(value, group, fallback) {
  const text = String(value ?? "");
  if (!text) {
    return text;
  }
  const key = text
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_+|_+$/g, "");
  const scope = `vsmod.${group}.${key}`;
  if (fallback && fallback !== text && !I18n.lookup(scope)) {
    return fallback;
  }
  return i18n(scope, { translatedFallback: text });
}

export function tagLabel(source, translated) {
  return localizeMetadata(source, "tag_names", translated);
}

export function tagSearchUrl({ id, category = "mods", source, assetId }) {
  if (id) {
    const params = new URLSearchParams({ tags: id });
    if (category !== "mods") {
      params.set("category", category);
    }
    return getURL(`/moddb?${params}`);
  }
  const params = new URLSearchParams({ name: source, asset_id: assetId });
  return getURL(`/moddb/tag?${params}`);
}

export function localizeDate(value) {
  return value ? longDate(value) : "";
}

export function relativeDate(value) {
  const timestamp = Date.parse(value);
  if (!Number.isFinite(timestamp)) {
    return "";
  }

  const difference = (timestamp - Date.now()) / 1000;
  const absoluteDifference = Math.abs(difference);
  const units = [
    ["year", 31_557_600],
    ["month", 2_629_800],
    ["week", 604_800],
    ["day", 86_400],
    ["hour", 3_600],
    ["minute", 60],
    ["second", 1],
  ];
  const [unit, seconds] =
    units.find(([, duration]) => absoluteDifference >= duration) ||
    units[units.length - 1];
  const locale = (document.documentElement.lang || "en").replaceAll("_", "-");
  try {
    return new Intl.RelativeTimeFormat(locale, {
      numeric: "auto",
      style: "short",
    }).format(Math.round(difference / seconds), unit);
  } catch {
    return new Intl.RelativeTimeFormat("en", {
      numeric: "auto",
      style: "short",
    }).format(Math.round(difference / seconds), unit);
  }
}
