import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import DButton from "discourse/ui-kit/d-button";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import dUniqueId from "discourse/ui-kit/helpers/d-unique-id";
import { i18n } from "discourse-i18n";
import VsmodModpackAddMod from "./modal/vsmod-modpack-add-mod";
import VsmodModpackReleaseSettings from "./modal/vsmod-modpack-release-settings";

export default class VsmodModpackReleaseEditor extends Component {
  @service modal;

  @tracked expanded = false;
  @tracked modDetails = {};
  contentsId = `vsmod-modpack-editor-${dUniqueId()}`;
  detailsLoaded = false;

  get mods() {
    return this.args.release.mods.map((mod) => ({
      ...(this.modDetails[mod.modId.toLowerCase()] || {}),
      ...mod,
      name:
        this.modDetails[mod.modId.toLowerCase()]?.name || mod.name || mod.modId,
    }));
  }

  async loadModDetails() {
    const ids = this.args.release.mods.map((mod) => mod.modId);
    if (!ids.length) {
      return;
    }
    try {
      const mods = [];
      for (let start = 0; start < ids.length; start += 200) {
        const result = await ajax("/moddb/modpacks/mods/details.json", {
          data: { ids: ids.slice(start, start + 200).join(",") },
        });
        mods.push(...result.mods);
      }
      if (!this.isDestroying) {
        this.modDetails = Object.fromEntries(
          mods.map((mod) => [mod.modId.toLowerCase(), mod])
        );
      }
    } catch {
      this.detailsLoaded = false;
    }
  }

  @action
  openSettings() {
    this.modal.show(VsmodModpackReleaseSettings, {
      model: {
        release: this.args.release,
        icons: this.args.icons,
        versions: this.args.versions,
        onSave: this.saveSettings,
      },
    });
  }

  @action
  saveSettings(release) {
    if (!this.isDestroying) {
      this.modDetails = {};
      this.detailsLoaded = false;
      this.args.onChange(release);
      if (this.expanded) {
        this.detailsLoaded = true;
        this.loadModDetails();
      }
    }
  }

  @action
  toggleMods() {
    this.expanded = !this.expanded;
    if (this.expanded && !this.detailsLoaded) {
      this.detailsLoaded = true;
      this.loadModDetails();
    }
  }

  @action
  openAddMod() {
    this.modal.show(VsmodModpackAddMod, {
      model: {
        version: this.args.release.modpackVersion,
        onAdd: this.addMod,
      },
    });
  }

  @action
  addMod(mod) {
    if (this.isDestroying) {
      return;
    }
    this.modDetails = {
      ...this.modDetails,
      [mod.modId.toLowerCase()]: mod,
    };
    const mods = this.args.release.mods.filter(
      (item) => item.modId.toLowerCase() !== mod.modId.toLowerCase()
    );
    mods.push({ modId: mod.modId, version: mod.version });
    this.args.onChange({ ...this.args.release, mods });
    this.expanded = true;
  }

  @action
  removeMod(id) {
    this.args.onChange({
      ...this.args.release,
      mods: this.args.release.mods.filter((mod) => mod.modId !== id),
    });
  }

  <template>
    <fieldset class="vsmod-modpack-editor">
      <legend class="sr-only">{{i18n "vsmod.modpack.release"}}</legend>
      <div class="vsmod-modpack-editor__header">
        <button
          type="button"
          class="vsmod-modpack-editor__icon"
          title={{i18n "vsmod.modpack.release_settings"}}
          {{on "click" this.openSettings}}
        >
          {{#if @release.iconUrl}}<img
              src={{@release.iconUrl}}
              alt=""
            />{{else if @release.modpackIcon}}<img
              src={{@release.modpackIcon}}
              alt=""
            />{{else}}{{dIcon "cubes"}}{{/if}}
        </button>
        <div class="vsmod-modpack-editor__identity">
          <strong title={{@name}}>{{@name}}</strong>
          <span title={{@release.modpackVersion}}>{{if
              @release.modpackVersion
              @release.modpackVersion
              (i18n "vsmod.modpack.new_release")
            }}</span>
        </div>
        <DButton
          @translatedLabel={{i18n
            "vsmod.modpack.mods_count"
            count=@release.mods.length
          }}
          @translatedTitle={{i18n
            "vsmod.modpack.mods_count"
            count=@release.mods.length
          }}
          @icon={{if this.expanded "chevron-up" "chevron-down"}}
          @action={{this.toggleMods}}
          @ariaExpanded={{this.expanded}}
          @ariaControls={{this.contentsId}}
          class="btn-flat vsmod-modpack-editor__toggle"
        />
        <DButton
          @label="vsmod.modpack.add_mod"
          @title="vsmod.modpack.add_mods"
          @icon="plus"
          @action={{this.openAddMod}}
          class="btn-flat vsmod-modpack-editor__add"
        />
        <DButton
          @translatedLabel={{if
            @release.gameVersion
            @release.gameVersion
            (i18n "vsmod.modpack.gameVersion")
          }}
          @action={{this.openSettings}}
          class="btn-flat vsmod-modpack-editor__game-version"
        />
        <DButton
          @icon="gear"
          @title="vsmod.modpack.release_settings"
          @action={{this.openSettings}}
          class="btn-flat vsmod-modpack-editor__settings"
        />
        <DButton
          @icon="trash-can"
          @title="vsmod.modpack.remove_release"
          @action={{@onRemove}}
          @disabled={{@onlyRelease}}
          class="btn-flat vsmod-modpack-editor__remove"
        />
      </div>
      {{#if this.expanded}}
        <ul id={{this.contentsId}} class="vsmod-modpack-editor__mods">
          {{#each this.mods key="modId" as |mod|}}
            <li class="vsmod-modpack-topic__mod-card">
              {{#if mod.logo}}<img
                  class="vsmod-modpack-topic__mod-cover"
                  src={{mod.logo}}
                  alt=""
                  loading="lazy"
                />{{else}}<div class="vsmod-modpack-topic__mod-cover">{{dIcon
                    "cubes"
                  }}</div>{{/if}}
              <div class="vsmod-modpack-topic__mod-copy">
                <div class="vsmod-modpack-topic__mod-meta">
                  {{#if mod.url}}<a
                      href={{mod.url}}
                      target="_blank"
                      rel="noopener noreferrer"
                    >{{mod.name}}</a>{{else}}<strong
                    >{{mod.name}}</strong>{{/if}}
                  <span>{{mod.version}}</span>
                </div>
                {{#if mod.author}}<p>{{mod.author}}</p>{{/if}}
                {{#if mod.summary}}<p>{{mod.summary}}</p>{{/if}}
              </div>
              <DButton
                @icon="trash-can"
                @translatedTitle={{i18n
                  "vsmod.modpack.remove_mod"
                  id=mod.modId
                }}
                @action={{fn this.removeMod mod.modId}}
                class="btn-flat vsmod-modpack-editor__delete-mod"
              />
            </li>
          {{else}}
            <li class="vsmod-modpack-editor__empty">{{i18n
                "vsmod.modpack.no_mods"
              }}</li>
          {{/each}}
        </ul>
      {{/if}}
    </fieldset>
  </template>
}
