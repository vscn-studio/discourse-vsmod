import Component from "@glimmer/component";
import { cached, tracked } from "@glimmer/tracking";
import { concat, fn, hash } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import DSegmentedControl from "discourse/components/d-segmented-control";
import ComboBox from "discourse/select-kit/components/combo-box";
import { eq } from "discourse/truth-helpers";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";
import { topicContent } from "../lib/vsmod-description";
import {
  localizeDate,
  localizeMetadata,
  tagLabel,
  tagSearchUrl,
} from "../lib/vsmod-localization";
import VsmodDownloadNotice from "./modal/vsmod-download-notice";
import VsmodTranslatedText from "./vsmod-translated-text";

export default class VsmodTopic extends Component {
  static shouldRender(args) {
    return (
      args.post?.post_number === 1 &&
      Boolean(args.post.vsmod) &&
      !args.post.hidden
    );
  }

  @service modal;

  @tracked tab = "description";
  @tracked selectedVersion = null;
  @tracked visibleCount = 20;

  get project() {
    return this.args.outletArgs.post.vsmod;
  }

  @cached
  get content() {
    return topicContent(this.args.outletArgs.post.cooked, this.project);
  }

  get hasNativeTranslation() {
    const post = this.args.outletArgs.post;
    return post.is_localized && !post.localization_outdated;
  }

  get descriptionTranslation() {
    return this.hasNativeTranslation && !this.content.excerpt
      ? this.content.cooked
      : null;
  }

  get tags() {
    return this.project.tags.map((source) => ({
      label: tagLabel(source, this.project.tag_labels?.[source]),
      href: tagSearchUrl({ source, assetId: this.project.asset_id }),
    }));
  }

  get side() {
    return localizeMetadata(this.project.side, "sides");
  }

  get syncedAt() {
    return localizeDate(this.project.synced_at);
  }

  get gameVersions() {
    return [
      ...new Set(
        this.project.releases.flatMap((release) => release.game_versions)
      ),
    ].reverse();
  }

  get gameVersionOptions() {
    return this.gameVersions.map((version) => ({ id: version, name: version }));
  }

  get filteredReleases() {
    return this.project.releases.filter(
      (release) =>
        !this.selectedVersion ||
        release.game_versions.includes(this.selectedVersion)
    );
  }

  get visibleReleases() {
    return this.filteredReleases
      .slice(0, this.visibleCount)
      .map((release, index) => ({
        ...release,
        translated_changelog:
          this.hasNativeTranslation &&
          this.content.changelogs[release.release_id],
        list_key: `release:${release.release_id ?? "missing"}:${index}`,
        created_text: localizeDate(release.created),
      }));
  }

  get hasMore() {
    return this.filteredReleases.length > this.visibleCount;
  }

  get latestReleases() {
    const identifiers = new Set();
    return this.filteredReleases.filter((release) => {
      if (!release.download_url) {
        return false;
      }

      if (!release.identifier) {
        return true;
      }

      if (identifiers.has(release.identifier)) {
        return false;
      }

      identifiers.add(release.identifier);
      return true;
    });
  }

  get externalLinks() {
    return this.project.external_links.map((link) => ({
      ...link,
      label: i18n(`vsmod.links.${link.kind}`),
    }));
  }

  get tabs() {
    return [
      { value: "description", label: i18n("vsmod.description") },
      { value: "files", label: i18n("vsmod.files") },
    ];
  }

  @action
  download(release, event) {
    if (!release.upstream_download_url) {
      return;
    }
    event.preventDefault();
    this.modal.show(VsmodDownloadNotice, { model: { release } });
  }

  @action
  setTab(tab) {
    this.tab = tab;
  }

  @action
  selectVersion(version) {
    this.selectedVersion = version;
    this.visibleCount = 20;
  }

  @action
  showMore() {
    this.visibleCount += 20;
  }

  <template>
    <div class="vsmod-topic">
      <div class="vsmod-topic__meta">
        {{#if this.project.logo}}<img
            class="vsmod-topic__logo"
            src={{this.project.logo}}
            alt=""
            loading="lazy"
          />{{/if}}
        <div class="vsmod-topic__details">
          <dl class="vsmod-topic__fields">
            {{#if this.project.author}}
              <div class="vsmod-topic__field">
                <dt>{{i18n "vsmod.author"}}</dt>
                <dd class="vsmod-topic__author">{{this.project.author}}</dd>
              </div>
            {{/if}}
            {{#if this.project.side}}
              <div class="vsmod-topic__field">
                <dt>{{i18n "vsmod.side_label"}}</dt>
                <dd>{{this.side}}</dd>
              </div>
            {{/if}}
            {{#if this.project.identifiers.length}}
              <div class="vsmod-topic__field vsmod-topic__field--wide">
                <dt>{{i18n "vsmod.mod_ids"}}</dt>
                <dd class="vsmod-topic__identifiers">
                  {{#each this.project.identifiers as |identifier|}}
                    <code>{{identifier}}</code>
                  {{/each}}
                </dd>
              </div>
            {{/if}}
            {{#if this.tags.length}}
              <div class="vsmod-topic__field vsmod-topic__field--wide">
                <dt>{{i18n "vsmod.tags"}}</dt>
                <dd class="vsmod-topic__tags">
                  {{#each this.tags as |tag|}}<a
                      href={{tag.href}}
                      class="vsmod-topic__tag raw-link"
                    >{{tag.label}}</a>{{/each}}
                </dd>
              </div>
            {{/if}}
          </dl>
          <div class="vsmod-topic__stats">
            <span>{{i18n
                "vsmod.downloads_count"
                count=this.project.downloads
              }}</span>
            <span>{{i18n
                "vsmod.official_comments_count"
                count=this.project.comments
              }}</span>
          </div>
          <div class="vsmod-topic__links">
            {{#if this.project.official_url}}<a
                href={{this.project.official_url}}
                target="_blank"
                rel="noopener noreferrer"
              >{{i18n "vsmod.original"}}</a>{{/if}}
            {{#each this.externalLinks as |link|}}<a
                href={{link.url}}
                target="_blank"
                rel="noopener noreferrer"
              >{{link.label}}</a>{{/each}}
          </div>
        </div>
      </div>
      {{#unless this.project.source_available}}<p
          class="vsmod-topic__notice"
        >{{i18n "vsmod.source_unavailable"}}</p>{{/unless}}
      {{#if this.project.synced_at}}<p class="vsmod-topic__synced">{{i18n
            "vsmod.synced"
            date=this.syncedAt
          }}</p>{{/if}}
      <div
        class="vsmod-topic__tabs"
        role="group"
        aria-label={{i18n "vsmod.sections"}}
      >
        <DSegmentedControl
          @name="vsmod-topic-tab"
          @label="vsmod.sections"
          @items={{this.tabs}}
          @value={{this.tab}}
          @onSelect={{this.setTab}}
        />
      </div>
      {{#if (eq this.tab "description")}}
        <div class="vsmod-topic__description">
          <VsmodTranslatedText
            @post={{@outletArgs.post}}
            @partId="description"
            @original={{this.project.description_cooked}}
            @nativeTranslation={{this.descriptionTranslation}}
            @decoratorState={{@outletArgs.decoratorState}}
          />
          {{#if this.project.screenshots.length}}
            <div class="vsmod-topic__gallery">
              {{#each this.project.screenshots as |screenshot|}}
                <a
                  href={{screenshot}}
                  target="_blank"
                  rel="noopener noreferrer"
                ><img
                    src={{screenshot}}
                    alt={{i18n "vsmod.screenshot"}}
                    loading="lazy"
                  /></a>
              {{/each}}
            </div>
          {{/if}}
        </div>
        {{#if this.project.source_available}}
          <div class="vsmod-topic__downloads">
            <h3>{{i18n "vsmod.latest_releases"}}</h3>
            {{#each this.latestReleases as |release|}}
              <div class="vsmod-topic__download">
                <div class="vsmod-release__info">
                  <div class="vsmod-release__title">
                    <span class="vsmod-release__name">{{if
                        release.identifier
                        release.identifier
                        release.filename
                      }}</span>
                    <span
                      class="vsmod-release__version"
                    >{{release.version}}</span>
                    {{#if release.prerelease}}<span
                        class="vsmod-topic__tag"
                      >{{i18n "vsmod.prerelease"}}</span>{{/if}}
                  </div>
                  {{#if release.game_versions_text}}
                    <div class="vsmod-release__compatibility">
                      <span>{{i18n "vsmod.game_version"}}</span>
                      <span>{{release.game_versions_text}}</span>
                    </div>
                  {{/if}}
                </div>
                <div class="vsmod-release__actions">
                  <a
                    class="btn btn-primary"
                    href={{release.download_url}}
                    rel="noopener noreferrer"
                    {{on "click" (fn this.download release)}}
                  >{{i18n "vsmod.download"}}</a>
                  {{#if release.install_url}}<a
                      class="btn btn-default"
                      href={{release.install_url}}
                      title={{i18n "vsmod.install_hint"}}
                    >{{i18n "vsmod.install"}}</a>{{/if}}
                </div>
              </div>
            {{else}}<p>{{i18n "vsmod.no_files"}}</p>{{/each}}
          </div>
        {{/if}}
      {{else}}
        <div class="vsmod-topic__file-filter">
          <label
            for={{concat "vsmod-version-" this.project.asset_id "-header"}}
          >{{i18n "vsmod.game_version"}}</label>
          <ComboBox
            @id={{concat "vsmod-version-" this.project.asset_id}}
            @content={{this.gameVersionOptions}}
            @value={{this.selectedVersion}}
            @onChange={{this.selectVersion}}
            @options={{hash
              none="vsmod.any_version"
              clearable=true
              filterable=true
              headerAriaLabel=(i18n "vsmod.game_version")
            }}
          />
        </div>
        <div class="vsmod-topic__releases">
          {{#each this.visibleReleases key="list_key" as |release|}}
            <section class="vsmod-release">
              <div class="vsmod-release__info">
                <h3 class="vsmod-release__title">
                  <span class="vsmod-release__name">{{if
                      release.identifier
                      release.identifier
                      release.filename
                    }}</span>
                  <span
                    class="vsmod-release__version"
                  >{{release.version}}</span>
                  {{#if release.prerelease}}<span
                      class="vsmod-topic__tag"
                    >{{i18n "vsmod.prerelease"}}</span>{{/if}}
                </h3>
                {{#if release.identifier}}
                  {{#if release.filename}}<p
                      class="vsmod-release__filename"
                    >{{release.filename}}</p>{{/if}}
                {{/if}}
                {{#if release.game_versions_text}}
                  <div class="vsmod-release__compatibility">
                    <span>{{i18n "vsmod.game_version"}}</span>
                    <span>{{release.game_versions_text}}</span>
                  </div>
                {{/if}}
                <div class="vsmod-release__facts">
                  {{#if release.created_text}}<span
                    >{{release.created_text}}</span>{{/if}}
                  <span>{{i18n
                      "vsmod.downloads_count"
                      count=release.downloads
                    }}</span>
                </div>
              </div>
              {{#if this.project.source_available}}
                <div class="vsmod-release__actions">
                  {{#if release.download_url}}<a
                      class="btn btn-primary"
                      href={{release.download_url}}
                      rel="noopener noreferrer"
                      {{on "click" (fn this.download release)}}
                    >{{i18n "vsmod.download"}}</a>{{/if}}
                  {{#if release.install_url}}<a
                      class="btn btn-default"
                      href={{release.install_url}}
                      title={{i18n "vsmod.install_hint"}}
                    >{{i18n "vsmod.install"}}</a>{{/if}}
                </div>
              {{/if}}
              {{#if release.changelog_cooked}}
                <details class="vsmod-release__changelog">
                  <summary>{{i18n "vsmod.changelog"}}</summary>
                  <VsmodTranslatedText
                    @post={{@outletArgs.post}}
                    @partId={{release.release_id}}
                    @original={{release.changelog_cooked}}
                    @nativeTranslation={{release.translated_changelog}}
                  />
                </details>
              {{/if}}
            </section>
          {{else}}<p>{{i18n "vsmod.no_files"}}</p>{{/each}}
        </div>
        {{#if this.hasMore}}<DButton
            @action={{this.showMore}}
            @label="vsmod.show_more"
          />{{/if}}
      {{/if}}
      <p class="vsmod-topic__comments-hint">{{i18n "vsmod.comments_hint"}}</p>
    </div>
  </template>
}
