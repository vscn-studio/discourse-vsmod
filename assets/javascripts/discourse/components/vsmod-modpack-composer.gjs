import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { array, fn } from "@ember/helper";
import { action } from "@ember/object";
import DButton from "discourse/ui-kit/d-button";
import VsmodModpackReleaseEditor from "./vsmod-modpack-release-editor";

class ModpackEditor extends Component {
  @tracked expanded = true;
  @tracked rows;
  nextId = 0;

  constructor() {
    super(...arguments);
    const manifest = JSON.parse(this.args.model.vsmodManifest);
    this.rows = (manifest.releases || [manifest]).map((release) => ({
      id: this.nextId++,
      release,
    }));
  }

  save() {
    this.args.model.set(
      "vsmodManifest",
      JSON.stringify({ releases: this.rows.map((row) => row.release) })
    );
  }

  get onlyRelease() {
    return this.rows.length === 1;
  }

  get icons() {
    const icons = new Map();
    for (const { release } of this.rows) {
      const id = release.iconUploadId || release.modpackIcon;
      if (id && !icons.has(id)) {
        icons.set(id, {
          id,
          url: release.iconUrl || release.modpackIcon,
          name: release.modpackVersion,
        });
      }
    }
    return [...icons.values()];
  }

  get versions() {
    return this.rows
      .map(({ release }) => release.modpackVersion)
      .filter(Boolean);
  }

  @action
  toggleDetails() {
    this.expanded = !this.expanded;
  }

  @action
  updateRelease(id, release) {
    this.rows = this.rows.map((row) => (row.id === id ? { id, release } : row));
    this.save();
  }

  @action
  addRelease() {
    this.expanded = true;
    this.rows = [
      {
        id: this.nextId++,
        release: {
          gameVersion: this.rows[0].release.gameVersion,
          modpackVersion: "",
          iconUploadId: this.rows[0].release.iconUploadId,
          iconUrl: this.rows[0].release.iconUrl,
          modpackIcon: this.rows[0].release.modpackIcon,
          modpackSummary: this.rows[0].release.modpackSummary,
          autoSync: this.rows[0].release.autoSync,
          mods: [],
        },
      },
      ...this.rows,
    ];
    this.save();
  }

  @action
  removeRelease(id) {
    if (this.onlyRelease) {
      return;
    }
    this.rows = this.rows.filter((row) => row.id !== id);
    this.save();
  }

  <template>
    <section class="vsmod-modpack-composer">
      <div class="vsmod-modpack-composer__toolbar">
        <DButton
          @action={{this.toggleDetails}}
          @label="vsmod.modpack.details"
          @icon={{if this.expanded "chevron-up" "chevron-down"}}
          @ariaExpanded={{this.expanded}}
          @ariaControls="vsmod-modpack-fields"
          class="btn-flat"
        />
        <DButton
          @action={{this.addRelease}}
          @label="vsmod.modpack.add_release"
          @icon="plus"
        />
      </div>
      {{#if this.expanded}}
        <div id="vsmod-modpack-fields" class="vsmod-modpack-composer__fields">
          {{#each this.rows key="id" as |row|}}
            <VsmodModpackReleaseEditor
              @release={{row.release}}
              @name={{@model.title}}
              @icons={{this.icons}}
              @versions={{this.versions}}
              @onChange={{fn this.updateRelease row.id}}
              @onRemove={{fn this.removeRelease row.id}}
              @onlyRelease={{this.onlyRelease}}
            />
          {{/each}}
        </div>
      {{/if}}
    </section>
  </template>
}

export default class VsmodModpackComposer extends Component {
  static shouldRender(args) {
    return (
      Boolean(args.model?.vsmodManifest) &&
      (args.model.creatingTopic || args.model.editingFirstPost)
    );
  }

  <template>
    {{#each (array @outletArgs.model) key="@identity" as |model|}}
      <ModpackEditor @model={{model}} />
    {{/each}}
  </template>
}
