import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn, hash } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import ComboBox from "discourse/select-kit/components/combo-box";
import DButton from "discourse/ui-kit/d-button";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";
import VsmodModChooser from "./vsmod-mod-chooser";

export default class VsmodModpackReleaseEditor extends Component {
  @tracked selectedMod = null;
  @tracked selectedVersion = null;
  @tracked versions = [];
  @tracked loading = false;
  @tracked importing = false;
  @tracked importName;
  @tracked error;
  versionRequest = 0;

  get selectedMods() {
    return this.selectedMod ? [this.selectedMod] : [];
  }

  get versionOptions() {
    return this.versions.map((release) => ({
      id: `${release.modId}@${release.version}`,
      name: `${release.modId}@${release.version}`,
    }));
  }

  get cannotAdd() {
    return !this.selectedVersion || this.loading || this.importing;
  }

  @action
  updateField(name, event) {
    this.args.onChange({ ...this.args.release, [name]: event.target.value });
  }

  @action
  async selectMod(value, item) {
    const request = ++this.versionRequest;
    this.selectedMod = value ? item : null;
    this.selectedVersion = null;
    this.versions = [];
    this.loading = Boolean(value);
    if (!value) {
      return;
    }
    try {
      const result = await ajax(`/moddb/modpacks/mods/${value}/releases.json`);
      if (!this.isDestroying && request === this.versionRequest) {
        this.versions = result.releases;
      }
    } catch (error) {
      if (!this.isDestroying && request === this.versionRequest) {
        popupAjaxError(error);
      }
    } finally {
      if (!this.isDestroying && request === this.versionRequest) {
        this.loading = false;
      }
    }
  }

  @action
  selectVersion(value) {
    this.selectedVersion = value;
  }

  @action
  addMod() {
    const release = this.versions.find(
      (row) => `${row.modId}@${row.version}` === this.selectedVersion
    );
    if (!release) {
      return;
    }
    const mods = this.args.release.mods.filter(
      (mod) => mod.modId.toLowerCase() !== release.modId.toLowerCase()
    );
    mods.push({ modId: release.modId, version: release.version });
    this.args.onChange({ ...this.args.release, mods });
  }

  @action
  removeMod(id) {
    this.args.onChange({
      ...this.args.release,
      mods: this.args.release.mods.filter((mod) => mod.modId !== id),
    });
  }

  @action
  async importFile(event) {
    const input = event.target;
    const file = input.files?.[0];
    if (!file) {
      return;
    }
    this.error = null;
    if (file.size > 1048576) {
      this.error = i18n("vsmod.modpack.import_error");
      input.value = "";
      return;
    }
    this.importing = true;
    try {
      const result = await ajax("/moddb/modpacks/import.json", {
        type: "POST",
        data: { manifest: await file.text() },
      });
      if (!this.isDestroying) {
        this.args.onChange({ ...this.args.release, mods: result.mods });
        this.importName = file.name;
      }
    } catch (error) {
      if (!this.isDestroying) {
        popupAjaxError(error);
      }
    } finally {
      if (!this.isDestroying) {
        this.importing = false;
      }
      input.value = "";
    }
  }

  <template>
    <fieldset class="vsmod-modpack-editor">
      <legend class="sr-only">{{i18n "vsmod.modpack.release"}}</legend>
      <div class="vsmod-modpack-editor__header">
        <label>
          <span>{{i18n "vsmod.modpack.gameVersion"}}</span>
          <input
            type="text"
            value={{@release.gameVersion}}
            required
            {{on "input" (fn this.updateField "gameVersion")}}
          />
        </label>
        <label>
          <span>{{i18n "vsmod.modpack.modpackVersion"}}</span>
          <input
            type="text"
            value={{@release.modpackVersion}}
            required
            {{on "input" (fn this.updateField "modpackVersion")}}
          />
        </label>
        <label class="btn btn-default vsmod-modpack-editor__import">
          {{dIcon "upload"}}
          <span>{{i18n "vsmod.modpack.import"}}</span>
          <input
            class="sr-only"
            type="file"
            accept=".json,application/json"
            disabled={{this.importing}}
            {{on "change" this.importFile}}
          />
        </label>
        <DButton
          @icon="trash-can"
          @title="vsmod.modpack.remove_release"
          @action={{@onRemove}}
          @disabled={{@onlyRelease}}
          class="btn-flat vsmod-modpack-editor__remove"
        />
      </div>
      <div class="vsmod-modpack-editor__selector">
        <VsmodModChooser
          class="vsmod-modpack-editor__project"
          @content={{this.selectedMods}}
          @value={{this.selectedMod.assetid}}
          @valueProperty="assetid"
          @nameProperty="name"
          @onChange={{this.selectMod}}
          @options={{hash headerAriaLabel=(i18n "vsmod.modpack.search_mods")}}
        />
        <ComboBox
          class="vsmod-modpack-editor__version"
          @content={{this.versionOptions}}
          @value={{this.selectedVersion}}
          @onChange={{this.selectVersion}}
          @options={{hash
            none="vsmod.modpack.choose_version"
            filterable=true
            disabled=this.loading
            headerAriaLabel=(i18n "vsmod.modpack.choose_version")
          }}
        />
        <DButton
          @label="vsmod.modpack.add_mod"
          @icon="plus"
          @action={{this.addMod}}
          @disabled={{this.cannotAdd}}
        />
      </div>
      {{#if this.loading}}<p role="status">{{i18n
            "vsmod.modpack.loading_versions"
          }}</p>{{/if}}
      {{#if this.importing}}<p role="status">{{i18n
            "vsmod.modpack.importing"
          }}</p>{{else if this.importName}}<p role="status">{{i18n
            "vsmod.modpack.imported"
            name=this.importName
          }}</p>{{/if}}
      <ul class="vsmod-modpack-editor__mods">
        {{#each @release.mods key="modId" as |mod|}}
          <li><span>{{mod.modId}}@{{mod.version}}</span><DButton
              @icon="xmark"
              @translatedTitle={{i18n "vsmod.modpack.remove_mod" id=mod.modId}}
              @action={{fn this.removeMod mod.modId}}
              class="btn-flat"
            /></li>
        {{/each}}
      </ul>
      {{#if this.error}}<p role="alert">{{this.error}}</p>{{/if}}
    </fieldset>
  </template>
}
