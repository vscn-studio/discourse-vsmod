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
