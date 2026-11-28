import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { concat } from "@ember/helper";
import { action } from "@ember/object";
import { ajax } from "discourse/lib/ajax";
import DButton from "discourse/ui-kit/d-button";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import dUniqueId from "discourse/ui-kit/helpers/d-unique-id";
import { i18n } from "discourse-i18n";

export default class VsmodModpackContents extends Component {
  @tracked mods;
  @tracked loading = false;
  @tracked error = false;
  @tracked expanded = false;
  contentsId = `vsmod-modpack-contents-${dUniqueId()}`;

  get items() {
    return (this.mods || this.args.release.mods).map((mod) => ({
      ...mod,
      name: mod.name || mod.modId,
      installUrl: `vintagestorymodinstall://${encodeURIComponent(mod.modId)}@${encodeURIComponent(mod.version)}`,
    }));
  }

  @action
  toggle() {
    this.expanded = !this.expanded;
    if (this.expanded && !this.mods && !this.loading) {
      this.load();
    }
  }

  @action
  async load() {
    this.loading = true;
    this.error = false;
    try {
      const result = await ajax(
        `/moddb/modpacks/${this.args.topicId}/contents.json`,
        {
          data: { version: this.args.release.modpackVersion },
        }
      );
      if (!this.isDestroying) {
        this.mods = result.mods;
      }
    } catch {
      if (!this.isDestroying) {
        this.error = true;
      }
    } finally {
      if (!this.isDestroying) {
        this.loading = false;
      }
    }
  }

  <template>
    <div class="vsmod-modpack-topic__mods">
      <DButton
        @action={{this.toggle}}
        @translatedLabel={{concat
          (i18n "vsmod.modpack.contents")
          " · "
          (i18n "vsmod.modpack.mods_count" count=@release.mods.length)
        }}
        @icon={{if this.expanded "chevron-up" "chevron-down"}}
        @ariaExpanded={{this.expanded}}
        @ariaControls={{this.contentsId}}
        class="btn-flat"
      />
      {{#if this.expanded}}
        <div id={{this.contentsId}}>
          {{#if this.loading}}<p role="status">{{i18n
                "vsmod.modpack.loading_mods"
              }}</p>{{/if}}
          {{#if this.error}}<DButton
              @label="vsmod.modpack.retry_mods"
              @action={{this.load}}
            />{{/if}}
          <div class="vsmod-modpack-topic__mod-list">
            {{#each this.items key="modId" as |mod|}}
              <article class="vsmod-modpack-topic__mod-card">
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
                    {{#if mod.author}}<span>{{mod.author}}</span>{{/if}}
                  </div>
                  {{#if mod.summary}}<p>{{mod.summary}}</p>{{/if}}
                </div>
                <a
                  class="btn btn-flat no-text"
                  href={{mod.installUrl}}
                  title={{i18n "vsmod.install_hint"}}
                  aria-label={{i18n "vsmod.install"}}
                >{{dIcon "download"}}</a>
              </article>
            {{/each}}
          </div>
        </div>
      {{/if}}
    </div>
  </template>
}
