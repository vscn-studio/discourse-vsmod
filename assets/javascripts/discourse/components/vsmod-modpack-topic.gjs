import Component from "@glimmer/component";
import PostCookedHtml from "discourse/components/post/cooked-html";
import getURL, { getAbsoluteURL } from "discourse/lib/get-url";
import { i18n } from "discourse-i18n";

export default class VsmodModpackTopic extends Component {
  static shouldRender(args) {
    return (
      args.post?.post_number === 1 &&
      Boolean(args.post.vsmod_modpack) &&
      !args.post.hidden
    );
  }

  get manifest() {
    return this.args.outletArgs.post.vsmod_modpack;
  }

  get downloadUrl() {
    return getURL(
      `/moddb/modpacks/${this.args.outletArgs.post.topic_id}/download`
    );
  }

  get installUrl() {
    return `mvl://modpack/v1/import?url=${encodeURIComponent(getAbsoluteURL(this.downloadUrl))}`;
  }

  get authors() {
    return this.manifest.modpackAuthors.join(", ");
  }

  <template>
    <div class="vsmod-modpack-topic">
      <header class="vsmod-modpack-topic__header">
        <div class="vsmod-modpack-topic__meta">
          <span>{{i18n
              "vsmod.modpack.version_label"
              version=this.manifest.modpackVersion
            }}</span>
          <span>{{i18n "vsmod.game_version"}}
            {{this.manifest.gameVersion}}</span>
          <span>{{i18n
              "vsmod.modpack.mods_count"
              count=this.manifest.mods.length
            }}</span>
          {{#if this.authors}}<span>{{i18n
                "vsmod.by_author"
                author=this.authors
              }}</span>{{/if}}
        </div>
        <a class="btn btn-primary" href={{this.downloadUrl}}>{{i18n
            "vsmod.modpack.download"
          }}</a>
        <a
          class="btn btn-default"
          href={{this.installUrl}}
          title={{i18n "vsmod.modpack.one_click_download_hint"}}
        >{{i18n "vsmod.modpack.one_click_download"}}</a>
        {{#if this.manifest.modpackWebsite}}<a
            class="btn btn-default"
            href={{this.manifest.modpackWebsite}}
            target="_blank"
            rel="noopener noreferrer"
          >{{i18n "vsmod.modpack.modpackWebsite"}}</a>{{/if}}
      </header>
      <PostCookedHtml
        @post={{@outletArgs.post}}
        @cooked={{@outletArgs.post.cooked}}
        @decoratorState={{@outletArgs.decoratorState}}
      />
      <details class="vsmod-modpack-topic__mods">
        <summary>{{i18n "vsmod.modpack.contents"}}</summary>
        <ul>{{#each this.manifest.mods key="modId" as |mod|}}<li><span>{{if
                  mod.name
                  mod.name
                  mod.modId
                }}</span><code
              >{{mod.modId}}@{{mod.version}}</code></li>{{/each}}</ul>
      </details>
    </div>
  </template>
}
