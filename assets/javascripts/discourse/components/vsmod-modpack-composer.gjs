import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";

export default class VsmodModpackComposer extends Component {
  static shouldRender(args) {
    return (
      Boolean(args.model?.vsmodManifest) &&
      (args.model.creatingTopic || args.model.editingFirstPost)
    );
  }

  @tracked importing = false;
  @tracked error;
  @tracked expanded = true;

  @action
  toggleDetails() {
    this.expanded = !this.expanded;
  }

  get model() {
    return this.args.outletArgs.model;
  }

  get manifest() {
    return JSON.parse(this.model.vsmodManifest);
  }

  get fields() {
    const manifest = this.manifest;
    return [
      "gameVersion",
      "modpackVersion",
      "modpackAuthors",
      "modpackTags",
      "modpackSummary",
      "modpackWebsite",
    ].map((name) => ({
      name,
      label: i18n(`vsmod.modpack.${name}`),
      value: Array.isArray(manifest[name])
        ? manifest[name].join(", ")
        : manifest[name],
    }));
  }

  get modsText() {
    return this.manifest.mods
      .map((mod) => `${mod.modId}@${mod.version}`)
      .join("\n");
  }

  @action
  updateField(name, event) {
    const manifest = this.manifest;
    const value = event.target.value;
    manifest[name] =
      name === "modpackAuthors" || name === "modpackTags"
        ? value
            .split(/[,，]/)
            .map((entry) => entry.trim())
            .filter(Boolean)
        : value;
    this.model.set("vsmodManifest", JSON.stringify(manifest));
  }

  @action
  updateMods(event) {
    const manifest = this.manifest;
    const previous = new Map(manifest.mods.map((mod) => [mod.modId, mod]));
    manifest.mods = event.target.value
      .split("\n")
      .filter((line) => line.trim())
      .map((line) => {
        const separator = line.lastIndexOf("@");
        const modId =
          separator < 0 ? line.trim() : line.slice(0, separator).trim();
        return {
          ...previous.get(modId),
          modId,
          version: separator < 0 ? "" : line.slice(separator + 1).trim(),
        };
      });
    this.model.set("vsmodManifest", JSON.stringify(manifest));
  }

  @action
  async importFile(event) {
    const file = event.target.files?.[0];
    if (!file) {
      return;
    }
    this.error = null;
    if (file.size > 1048576) {
      this.error = i18n("vsmod.modpack.import_error");
      return;
    }
    this.importing = true;
    try {
      const result = await ajax("/moddb/modpacks/import.json", {
        type: "POST",
        data: { manifest: await file.text() },
      });
      this.model.setProperties({
        vsmodManifest: JSON.stringify(result.manifest),
        title: result.manifest.modpackName,
        reply: result.manifest.modpackDescription,
      });
    } catch (error) {
      popupAjaxError(error);
    } finally {
      this.importing = false;
      event.target.value = "";
    }
  }

  <template>
    <section class="vsmod-modpack-composer">
      <DButton
        @action={{this.toggleDetails}}
        @label="vsmod.modpack.details"
        @icon={{if this.expanded "chevron-up" "chevron-down"}}
        class="btn-flat"
        aria-expanded={{this.expanded}}
        aria-controls="vsmod-modpack-fields"
      />
      {{#if this.expanded}}
        <div id="vsmod-modpack-fields" class="vsmod-modpack-composer__fields">
          <label class="vsmod-modpack-composer__import">
            <span>{{i18n "vsmod.modpack.import"}}</span>
            <input
              type="file"
              accept=".json,application/json"
              disabled={{this.importing}}
              {{on "change" this.importFile}}
            />
          </label>
          {{#each this.fields key="name" as |field|}}
            <label>
              <span>{{field.label}}</span>
              <input
                type="text"
                value={{field.value}}
                {{on "change" (fn this.updateField field.name)}}
              />
            </label>
          {{/each}}
          <label class="vsmod-modpack-composer__mods">
            <span>{{i18n "vsmod.modpack.mods"}}</span>
            <textarea
              rows="3"
              value={{this.modsText}}
              placeholder={{i18n "vsmod.modpack.mods_placeholder"}}
              {{on "change" this.updateMods}}
            ></textarea>
          </label>
        </div>
        <p class="vsmod-modpack-composer__hint">{{i18n
            "vsmod.modpack.composer_hint"
          }}</p>
      {{/if}}
      {{#if this.error}}<p role="alert">{{this.error}}</p>{{/if}}
    </section>
  </template>
}
