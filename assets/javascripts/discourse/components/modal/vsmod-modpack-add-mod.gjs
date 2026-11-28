import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { hash } from "@ember/helper";
import { action } from "@ember/object";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import ComboBox from "discourse/select-kit/components/combo-box";
import DButton from "discourse/ui-kit/d-button";
import DModal from "discourse/ui-kit/d-modal";
import DModalCancel from "discourse/ui-kit/d-modal-cancel";
import { i18n } from "discourse-i18n";
import VsmodModChooser from "../vsmod-mod-chooser";

export default class VsmodModpackAddMod extends Component {
  @tracked selectedMod = null;
  @tracked selectedVersion = null;
  @tracked versions = [];
  @tracked loading = false;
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
    return !this.selectedVersion || this.loading;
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
    this.args.model.onAdd({
      modId: release.modId,
      version: release.version,
      name: this.selectedMod.name,
      logo: this.selectedMod.logo,
      author: this.selectedMod.author,
      summary: this.selectedMod.summary,
      url: this.selectedMod.url,
    });
    this.args.closeModal();
  }

  <template>
    <DModal
      @title={{i18n "vsmod.modpack.add_mods"}}
      @subtitle={{@model.version}}
      @closeModal={{@closeModal}}
      class="vsmod-modpack-add-mod"
    >
      <:body>
        <div class="vsmod-modpack-add-mod__fields">
          <div>
            <label for="vsmod-modpack-project-header">{{i18n
                "vsmod.modpack.search_mods"
              }}</label>
            <VsmodModChooser
              @id="vsmod-modpack-project"
              class="vsmod-modpack-editor__project"
              @content={{this.selectedMods}}
              @value={{this.selectedMod.assetid}}
              @valueProperty="assetid"
              @nameProperty="name"
              @onChange={{this.selectMod}}
              @options={{hash
                headerAriaLabel=(i18n "vsmod.modpack.search_mods")
              }}
            />
          </div>
          <div>
            <label for="vsmod-modpack-version-header">{{i18n
                "vsmod.modpack.choose_version"
              }}</label>
            <ComboBox
              @id="vsmod-modpack-version"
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
          </div>
        </div>
        {{#if this.loading}}
          <p role="status">{{i18n "vsmod.modpack.loading_versions"}}</p>
        {{/if}}
      </:body>
      <:footer>
        <DButton
          @label="vsmod.modpack.add_mod"
          @icon="plus"
          @action={{this.addMod}}
          @disabled={{this.cannotAdd}}
          class="btn-primary vsmod-modpack-add-mod__submit"
        />
        <DModalCancel @close={{@closeModal}} />
      </:footer>
    </DModal>
  </template>
}
