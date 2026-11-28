import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import DButton from "discourse/ui-kit/d-button";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import dUniqueId from "discourse/ui-kit/helpers/d-unique-id";
import { i18n } from "discourse-i18n";
import VsmodModpackAddMod from "./modal/vsmod-modpack-add-mod";
import VsmodModpackReleaseSettings from "./modal/vsmod-modpack-release-settings";

export default class VsmodModpackReleaseEditor extends Component {
  @service modal;

  @tracked expanded = false;
  contentsId = `vsmod-modpack-editor-${dUniqueId()}`;

  @action
  openSettings() {
    this.modal.show(VsmodModpackReleaseSettings, {
      model: {
        release: this.args.release,
        icons: this.args.icons,
        onSave: this.saveSettings,
      },
    });
  }

  @action
  saveSettings(release) {
    if (!this.isDestroying) {
      this.args.onChange(release);
    }
  }

  @action
  toggleMods() {
    this.expanded = !this.expanded;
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
    const mods = this.args.release.mods.filter(
      (item) => item.modId.toLowerCase() !== mod.modId.toLowerCase()
    );
    mods.push(mod);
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
          {{#each @release.mods key="modId" as |mod|}}
            <li class="vsmod-modpack-topic__mod-card">
              <div class="vsmod-modpack-topic__mod-cover">{{dIcon
                  "cubes"
                }}</div>
              <div class="vsmod-modpack-topic__mod-copy">
                <div class="vsmod-modpack-topic__mod-meta">
                  <strong>{{mod.modId}}</strong>
                  <span>{{mod.version}}</span>
                </div>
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
