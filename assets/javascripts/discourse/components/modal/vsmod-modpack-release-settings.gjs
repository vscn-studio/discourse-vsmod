import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import { eq } from "discourse/truth-helpers";
import DButton from "discourse/ui-kit/d-button";
import DModal from "discourse/ui-kit/d-modal";
import DModalCancel from "discourse/ui-kit/d-modal-cancel";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";

export default class VsmodModpackReleaseSettings extends Component {
  @tracked release;
  @tracked icons;
  @tracked busy = false;
  @tracked error;
  @tracked importName;
  @tracked dropTarget;
  @tracked removedMods = [];
  @tracked syncPreviewLoaded = false;

  constructor() {
    super(...arguments);
    this.release = structuredClone(this.args.model.release);
    this.icons = this.args.model.icons || [];
  }

  get pendingIcon() {
    return !this.release.iconUploadId &&
      this.release.modpackIcon &&
      !this.iconUrl
      ? this.release.modpackIcon
      : null;
  }

  get configs() {
    return (this.release.modConfigs || []).map((file) => ({
      ...file,
      pending: !file.uploadId && !/^https?:\/\//.test(file.url || ""),
    }));
  }

  get iconUrl() {
    return (
      this.icons.find((icon) => icon.id === this.release.iconUploadId)?.url ||
      (/^https?:\/\//.test(this.release.modpackIcon || "")
        ? this.release.modpackIcon
        : null)
    );
  }

  get selectedIcon() {
    return this.release.iconUploadId || this.release.modpackIcon || "";
  }

  get autoSync() {
    return this.release.autoSync || { enabled: false, url: "" };
  }

  get autoSyncDisabled() {
    return !this.autoSync.enabled;
  }

  get removedModsText() {
    return this.removedMods.join(", ");
  }

  get iconOptions() {
    if (
      this.release.modpackIcon &&
      !this.icons.some((icon) => icon.id === this.release.modpackIcon)
    ) {
      return [
        ...this.icons,
        {
          id: this.release.modpackIcon,
          name: i18n("vsmod.modpack.imported_icon"),
        },
      ];
    }
    return this.icons;
  }

  @action
  updateField(name, event) {
    this.release = { ...this.release, [name]: event.target.value };
  }

  @action
  updateAutoSyncEnabled(event) {
    this.release = {
      ...this.release,
      autoSync: {
        ...(this.release.autoSync || {}),
        enabled: event.target.checked,
      },
    };
    if (event.target.checked && this.autoSync.url) {
      this.loadAutoSyncPreview();
    }
  }

  @action
  updateAutoSyncUrl(event) {
    this.release = {
      ...this.release,
      autoSync: {
        ...(this.release.autoSync || {}),
        url: event.target.value,
      },
    };
    this.syncPreviewLoaded = false;
  }

  @action
  loadAutoSyncPreview() {
    const url = this.autoSync.url.trim();
    if (!url || this.busy) {
      return;
    }
    this.busy = true;
    ajax("/moddb/modpacks/auto-sync/preview.json", {
      type: "POST",
      data: {
        url,
        versions: this.args.model.versions || [],
      },
    })
      .then((result) => {
        if (!this.isDestroying && this.autoSync.url.trim() === url) {
          this.release = {
            ...this.release,
            mods: result.mods,
            modpackVersion:
              this.release.mods?.length > 0
                ? this.release.modpackVersion || result.modpackVersion
                : result.modpackVersion,
          };
          this.syncPreviewLoaded = true;
        }
      })
      .catch((error) => {
        if (!this.isDestroying) {
          popupAjaxError(error);
        }
      })
      .finally(() => {
        if (!this.isDestroying) {
          this.busy = false;
        }
      });
  }

  @action
  reuseIcon(event) {
    const release = { ...this.release };
    delete release.iconUploadId;
    delete release.modpackIcon;
    delete release.iconUrl;
    const icon = this.iconOptions.find(
      (option) => String(option.id) === event.target.value
    );
    if (typeof icon?.id === "number") {
      release.iconUploadId = icon.id;
      release.iconUrl = icon.url;
    } else if (icon) {
      release.modpackIcon = icon.id;
    }
    this.release = release;
  }

  @action
  updatePath(index, event) {
    this.release = {
      ...this.release,
      modConfigs: this.release.modConfigs.map((file, i) =>
        i === index ? { ...file, path: event.target.value } : file
      ),
    };
  }

  @action
  removeConfig(index) {
    this.release = {
      ...this.release,
      modConfigs: this.release.modConfigs.filter((_, i) => i !== index),
    };
  }

  async upload(file, kind) {
    const data = new FormData();
    data.append("file", file);
    data.append("kind", kind);
    return ajax("/moddb/modpacks/uploads.json", {
      type: "POST",
      data,
      processData: false,
      contentType: false,
    });
  }

  @action
  dragOver(kind, event) {
    event.preventDefault();
    if (!this.busy) {
      this.dropTarget = kind;
    }
  }

  @action
  dragLeave(kind, event) {
    if (
      this.dropTarget === kind &&
      !event.currentTarget.contains(event.relatedTarget)
    ) {
      this.dropTarget = null;
    }
  }

  @action
  dropFiles(kind, event) {
    event.preventDefault();
    this.dropTarget = null;
    this.importSelection(kind, Array.from(event.dataTransfer?.files || []));
  }

  @action
  importFiles(kind, event) {
    const input = event.target;
    this.importSelection(kind, Array.from(input.files || []), input);
  }

  async importSelection(kind, files, input = null) {
    if (!files.length || this.busy) {
      return;
    }
    this.busy = true;
    this.error = null;
    try {
      if (kind === "manifest") {
        if (files[0].size > 1048576) {
          this.error = i18n("vsmod.modpack.import_error");
          return;
        }
        const imported = await ajax("/moddb/modpacks/import.json", {
          type: "POST",
          data: { manifest: await files[0].text() },
        });
        if (!this.isDestroying) {
          const { removedMods = [], ...importedRelease } = imported;
          const release = { ...this.release };
          if (
            Object.hasOwn(importedRelease, "modpackIcon") ||
            importedRelease.iconUploadId
          ) {
            delete release.iconUploadId;
            delete release.modpackIcon;
            delete release.iconUrl;
          }
          this.release = { ...release, ...importedRelease };
          this.removedMods = removedMods;
          this.importName = files[0].name;
        }
      } else if (kind === "icon") {
        const upload = await this.upload(files[0], kind);
        if (!this.isDestroying) {
          this.icons = [
            ...this.icons.filter((icon) => icon.id !== upload.id),
            { id: upload.id, url: upload.url, name: upload.name },
          ];
          const release = { ...this.release };
          delete release.modpackIcon;
          this.release = {
            ...release,
            iconUploadId: upload.id,
            iconUrl: upload.url,
          };
        }
      } else {
        // Keep successful uploads if a later file fails so it can be retried independently.
        for (const file of files) {
          const upload = await this.upload(file, kind);
          if (this.isDestroying) {
            return;
          }
          const path = file.webkitRelativePath || file.name;
          const configs = this.release.modConfigs || [];
          const match = configs.find(
            (config) =>
              config.path === path ||
              (!config.uploadId &&
                !/^https?:\/\//.test(config.url) &&
                config.url?.replaceAll("\\", "/").split("/").pop() ===
                  file.name)
          );
          this.release = {
            ...this.release,
            modConfigs: [
              ...configs.filter((config) => config !== match),
              { path: match?.path || path, uploadId: upload.id },
            ],
          };
        }
      }
    } catch (error) {
      if (!this.isDestroying) {
        popupAjaxError(error);
      }
    } finally {
      if (!this.isDestroying) {
        this.busy = false;
      }
      if (input) {
        input.value = "";
      }
    }
  }

  @action
  save(event) {
    event.preventDefault();
    if (this.busy) {
      return;
    }
    const unresolved =
      (!this.release.iconUploadId &&
        this.release.modpackIcon &&
        !/^https?:\/\//.test(this.release.modpackIcon)) ||
      this.release.modConfigs?.some(
        (file) => !file.uploadId && !/^https?:\/\//.test(file.url || "")
      );
    if (unresolved) {
      this.error = i18n("vsmod.modpack.missing_resources");
      return;
    }
    this.args.model.onSave({
      ...this.release,
      autoSync: this.autoSync,
    });
    this.args.closeModal();
  }

  <template>
    <DModal
      @title={{i18n "vsmod.modpack.release_settings"}}
      @closeModal={{@closeModal}}
      class="vsmod-modpack-settings"
    >
      <:body>
        <form id="vsmod-modpack-settings-form" {{on "submit" this.save}}>
          <fieldset disabled={{this.busy}}>
            <div class="vsmod-modpack-settings__versions">
              <label>
                <span>{{i18n "vsmod.modpack.modpackVersion"}}</span>
                <input
                  class="d-input"
                  type="text"
                  required
                  value={{this.release.modpackVersion}}
                  placeholder="1.2.3"
                  aria-describedby="vsmod-modpack-version-hint"
                  {{on "input" (fn this.updateField "modpackVersion")}}
                />
                <span
                  id="vsmod-modpack-version-hint"
                  class="vsmod-modpack-settings__hint"
                >{{i18n "vsmod.modpack.version_format_hint"}}</span>
              </label>
              <label><span>{{i18n "vsmod.modpack.gameVersion"}}</span><input
                  class="d-input"
                  type="text"
                  required
                  value={{this.release.gameVersion}}
                  placeholder="1.22.7"
                  {{on "input" (fn this.updateField "gameVersion")}}
                /></label>
            </div>
            <div class="vsmod-modpack-settings__summary">
              <label>{{i18n "vsmod.modpack.summary"}}</label>
              <input
                class="d-input"
                type="text"
                value={{this.release.modpackSummary}}
                {{on "input" (fn this.updateField "modpackSummary")}}
              />
            </div>
            <div class="vsmod-modpack-settings__auto-sync">
              <label class="checkbox-label">
                <input
                  type="checkbox"
                  checked={{this.autoSync.enabled}}
                  {{on "change" this.updateAutoSyncEnabled}}
                />
                {{i18n "vsmod.modpack.auto_sync"}}
              </label>
              <label>
                <span>{{i18n "vsmod.modpack.auto_sync_url"}}</span>
                <input
                  class="d-input"
                  type="url"
                  value={{this.autoSync.url}}
                  placeholder="https://api.example.com/api"
                  disabled={{this.autoSyncDisabled}}
                  {{on "input" this.updateAutoSyncUrl}}
                  {{on "change" this.loadAutoSyncPreview}}
                />
              </label>
            </div>
            <div
              class="file-uploader no-image vsmod-modpack-settings__manifest-uploader"
            >
              <div
                class="file-uploader__preview input-xxlarge vsmod-modpack-settings__upload-target"
                data-dragging={{eq this.dropTarget "manifest"}}
                {{on "dragover" (fn this.dragOver "manifest")}}
                {{on "dragleave" (fn this.dragLeave "manifest")}}
                {{on "drop" (fn this.dropFiles "manifest")}}
              >
                <div class="file-uploader__controls">
                  <label
                    class="btn btn-transparent"
                    for="vsmod-modpack-manifest-file"
                  >{{dIcon "upload"}}<span>{{i18n
                        "vsmod.modpack.import"
                      }}</span><input
                      id="vsmod-modpack-manifest-file"
                      class="sr-only"
                      type="file"
                      accept=".json,application/json"
                      {{on "change" (fn this.importFiles "manifest")}}
                    /></label>
                </div>
              </div>
            </div>
            <section class="vsmod-modpack-settings__icon">
              <h3>{{i18n "vsmod.modpack.icon"}}</h3>
              <div class="vsmod-modpack-settings__icon-layout">
                <div
                  class="file-uploader no-repeat contain-image vsmod-modpack-settings__icon-uploader"
                >
                  <div class="file-uploader__preview input-xxlarge">
                    {{#if this.iconUrl}}<img
                        src={{this.iconUrl}}
                        alt=""
                      />{{else}}{{dIcon "image"}}{{/if}}
                  </div>
                </div>
                <div
                  class="file-uploader no-image vsmod-modpack-settings__icon-controls"
                >
                  <div
                    class="file-uploader__preview input-xxlarge vsmod-modpack-settings__upload-target"
                    data-dragging={{eq this.dropTarget "icon"}}
                    {{on "dragover" (fn this.dragOver "icon")}}
                    {{on "dragleave" (fn this.dragLeave "icon")}}
                    {{on "drop" (fn this.dropFiles "icon")}}
                  >
                    <div class="file-uploader__controls">
                      <label
                        class="btn btn-transparent"
                        for="vsmod-modpack-icon-file"
                      >{{dIcon "upload"}}<span>{{i18n
                            "vsmod.modpack.upload_icon"
                          }}</span><input
                          id="vsmod-modpack-icon-file"
                          class="sr-only"
                          type="file"
                          accept="image/png,image/jpeg,image/webp"
                          {{on "change" (fn this.importFiles "icon")}}
                        /></label>
                    </div>
                    {{#if this.pendingIcon}}<p
                        class="vsmod-modpack-settings__hint"
                      >{{i18n
                          "vsmod.modpack.pending_resource"
                          name=this.pendingIcon
                        }}</p>{{/if}}
                  </div>
                  <label class="vsmod-modpack-settings__icon-select"><select
                      aria-label={{i18n "vsmod.modpack.reuse_icon"}}
                      {{on "change" this.reuseIcon}}
                    ><option
                        value=""
                        selected={{eq this.selectedIcon ""}}
                      >{{i18n "vsmod.modpack.no_icon"}}</option>{{#each
                        this.iconOptions
                        as |icon|
                      }}<option
                          value={{icon.id}}
                          selected={{eq icon.id this.selectedIcon}}
                        >{{icon.name}}</option>{{/each}}</select></label>
                </div>
              </div>
            </section>
            <section>
              <h3>{{i18n "vsmod.modpack.config_files"}}</h3>
              <div
                class="file-uploader no-image vsmod-modpack-settings__config-uploader"
              >
                <div
                  class="file-uploader__preview input-xxlarge vsmod-modpack-settings__upload-target"
                  data-dragging={{eq this.dropTarget "config"}}
                  {{on "dragover" (fn this.dragOver "config")}}
                  {{on "dragleave" (fn this.dragLeave "config")}}
                  {{on "drop" (fn this.dropFiles "config")}}
                >
                  <div class="file-uploader__controls">
                    <div class="vsmod-modpack-settings__upload-content">
                      <label
                        class="btn btn-transparent"
                        for="vsmod-modpack-config-files"
                      >{{dIcon "upload"}}<span>{{i18n
                            "vsmod.modpack.upload_configs"
                          }}</span><input
                          id="vsmod-modpack-config-files"
                          class="sr-only"
                          type="file"
                          multiple
                          {{on "change" (fn this.importFiles "config")}}
                        /></label>
                      <span class="control-instructions">{{i18n
                          "vsmod.modpack.config_hint"
                        }}</span>
                    </div>
                  </div>
                </div>
              </div>
              <ul class="vsmod-modpack-settings__configs">
                {{#each this.configs key="@index" as |file index|}}
                  <li><div class="vsmod-modpack-settings__config"><input
                        class="d-input"
                        aria-label={{i18n "vsmod.modpack.config_path"}}
                        type="text"
                        value={{file.path}}
                        required
                        {{on "input" (fn this.updatePath index)}}
                      />{{#if file.pending}}<span
                          class="vsmod-modpack-settings__hint"
                        >{{i18n
                            "vsmod.modpack.pending_resource"
                            name=file.url
                          }}</span>{{/if}}</div><DButton
                      @icon="trash-can"
                      @title="vsmod.modpack.remove_file"
                      @action={{fn this.removeConfig index}}
                      @disabled={{this.busy}}
                      class="btn-flat"
                    /></li>
                {{/each}}
              </ul>
            </section>
          </fieldset>
        </form>
        {{#if this.busy}}<p role="status">{{i18n
              "vsmod.modpack.importing"
            }}</p>{{/if}}
        {{#if this.importName}}<p role="status">{{i18n
              "vsmod.modpack.imported"
              name=this.importName
            }}</p>{{/if}}
        {{#if this.removedMods.length}}<p role="status">{{i18n
              "vsmod.modpack.removed_unknown_mods"
              mods=this.removedModsText
            }}</p>{{/if}}
        {{#if this.syncPreviewLoaded}}<p role="status">{{i18n
              "vsmod.modpack.sync_preview_loaded"
            }}</p>{{/if}}
        {{#if this.error}}<p role="alert">{{this.error}}</p>{{/if}}
      </:body>
      <:footer>
        <DButton
          @label="save"
          @type="submit"
          @disabled={{this.busy}}
          form="vsmod-modpack-settings-form"
          class="btn-primary vsmod-modpack-settings__save"
        />
        <DModalCancel @close={{@closeModal}} />
      </:footer>
    </DModal>
  </template>
}
