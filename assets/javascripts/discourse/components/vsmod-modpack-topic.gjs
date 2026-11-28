import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { action } from "@ember/object";
import PostCookedHtml from "discourse/components/post/cooked-html";
import getURL, { getAbsoluteURL } from "discourse/lib/get-url";
import { eq } from "discourse/truth-helpers";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";
import VsmodModpackContents from "./vsmod-modpack-contents";

export default class VsmodModpackTopic extends Component {
  static shouldRender(args) {
    return (
      args.post?.post_number === 1 &&
      Boolean(args.post.vsmod_modpack) &&
      !args.post.hidden
    );
  }

  @tracked tab = "description";

  get releases() {
    const post = this.args.outletArgs.post;
    const manifest = post.vsmod_modpack;
    return (manifest.releases || [manifest]).map((release) => {
      const path = `/moddb/modpacks/${post.topic_id}`;
      const query = `?version=${encodeURIComponent(release.modpackVersion)}`;
      const manifestUrl = getURL(`${path}/manifest.json${query}`);
      return {
        ...release,
        contentKey: JSON.stringify([post.topic_id, release]),
        downloadUrl: getURL(`${path}/download.json${query}`),
        installUrl: `mvl://modpack/v1/import?url=${encodeURIComponent(getAbsoluteURL(manifestUrl))}`,
      };
    });
  }

  get latest() {
    return this.releases[0];
  }

  @action
  setTab(tab) {
    this.tab = tab;
  }

  <template>
    <div class="vsmod-topic vsmod-modpack-topic">
      <div class="vsmod-topic__meta">
        {{#if this.latest.iconUrl}}<img
            class="vsmod-topic__logo"
            src={{this.latest.iconUrl}}
            alt=""
          />{{else if this.latest.modpackIcon}}<img
            class="vsmod-topic__logo"
            src={{this.latest.modpackIcon}}
            alt=""
          />{{/if}}
        <div class="vsmod-topic__details">
          <dl class="vsmod-topic__fields">
            <div class="vsmod-topic__field"><dt>{{i18n "vsmod.author"}}</dt><dd
              >{{@outletArgs.post.username}}</dd></div>
            <div class="vsmod-topic__field"><dt>{{i18n
                  "vsmod.modpack.modpackVersion"
                }}</dt><dd>{{this.latest.modpackVersion}}</dd></div>
            <div class="vsmod-topic__field"><dt>{{i18n
                  "vsmod.modpack.gameVersion"
                }}</dt><dd>{{this.latest.gameVersion}}</dd></div>
          </dl>
          <div class="vsmod-topic__stats"><span>{{i18n
                "vsmod.modpack.mods_count"
                count=this.latest.mods.length
              }}</span></div>
          <div class="vsmod-release__actions">
            <a
              class="btn btn-primary raw-link"
              href={{this.latest.downloadUrl}}
              download="modpack.json"
            >{{i18n "vsmod.modpack.download"}}</a>
            <a
              class="btn btn-default"
              href={{this.latest.installUrl}}
              title={{i18n "vsmod.modpack.one_click_download_hint"}}
            >{{i18n "vsmod.modpack.one_click_download"}}</a>
          </div>
        </div>
      </div>
      <div
        class="vsmod-topic__tabs"
        role="group"
        aria-label={{i18n "vsmod.sections"}}
      >
        <DButton
          @label="vsmod.description"
          @action={{fn this.setTab "description"}}
          @ariaPressed={{eq this.tab "description"}}
          class={{if (eq this.tab "description") "btn-primary"}}
        />
        <DButton
          @label="vsmod.modpack.versions"
          @action={{fn this.setTab "versions"}}
          @ariaPressed={{eq this.tab "versions"}}
          class={{if (eq this.tab "versions") "btn-primary"}}
        />
      </div>
      {{#if (eq this.tab "description")}}
        <div class="vsmod-topic__description">
          <PostCookedHtml
            @post={{@outletArgs.post}}
            @cooked={{@outletArgs.post.cooked}}
            @decoratorState={{@outletArgs.decoratorState}}
          />
        </div>
      {{else}}
        <div class="vsmod-topic__releases">
          {{#each this.releases key="contentKey" as |release|}}
            <section class="vsmod-release">
              <div class="vsmod-release__identity">
                {{#if release.iconUrl}}<img
                    class="vsmod-modpack-topic__release-icon"
                    src={{release.iconUrl}}
                    alt=""
                  />{{else if release.modpackIcon}}<img
                    class="vsmod-modpack-topic__release-icon"
                    src={{release.modpackIcon}}
                    alt=""
                  />{{/if}}
                <div class="vsmod-release__info">
                  <h3 class="vsmod-release__title"><span
                      class="vsmod-release__version"
                    >{{release.modpackVersion}}</span></h3>
                  <div class="vsmod-release__compatibility"><span>{{i18n
                        "vsmod.game_version"
                      }}</span><span>{{release.gameVersion}}</span></div>
                </div>
              </div>
              <div class="vsmod-release__actions">
                <a
                  class="btn btn-primary raw-link"
                  href={{release.downloadUrl}}
                  download="modpack.json"
                >{{i18n "vsmod.modpack.download"}}</a>
                <a
                  class="btn btn-default"
                  href={{release.installUrl}}
                  title={{i18n "vsmod.modpack.one_click_download_hint"}}
                >{{i18n "vsmod.modpack.one_click_download"}}</a>
              </div>
              <VsmodModpackContents
                @release={{release}}
                @topicId={{@outletArgs.post.topic_id}}
              />
            </section>
          {{/each}}
        </div>
      {{/if}}
    </div>
  </template>
}
