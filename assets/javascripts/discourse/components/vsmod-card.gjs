import Component from "@glimmer/component";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import getURL from "discourse/lib/get-url";
import { i18n } from "discourse-i18n";
import {
  relativeDate,
  tagLabel,
  tagSearchUrl,
} from "../lib/vsmod-localization";

export default class VsmodCard extends Component {
  get tags() {
    const { item, category, tagsByName } = this.args;
    return (item.source_tags ?? item.tags ?? []).map((source, index) => {
      const tag = tagsByName.get(source.toLowerCase());
      return {
        resolveOnServer: !tag,
        label:
          tag?.name ??
          (item.modpack ? source : tagLabel(source, item.tags[index])),
        href:
          tag || !item.modpack
            ? tagSearchUrl({
                id: tag?.id,
                category,
                source,
                assetId: item.assetid,
              })
            : null,
      };
    });
  }

  get href() {
    return getURL(
      this.args.item.topic_url || `/moddb?open=${this.args.item.assetid}`
    );
  }

  get updatedAt() {
    return relativeDate(this.args.item.updated_at);
  }

  <template>
    <article class="vsmod-card" data-unavailable={{@item.topic_unavailable}}>
      <div class="vsmod-card__image">
        {{#if @item.logo}}
          <img src={{@item.logo}} alt="" loading="lazy" />
        {{else}}
          <span class="vsmod-card__placeholder" aria-hidden="true">{{i18n
              "vsmod.logo_placeholder"
            }}</span>
        {{/if}}
      </div>
      <div class="vsmod-card__body">
        <h2 class="vsmod-card__title"><a
            class="vsmod-card__link"
            href={{this.href}}
            {{on "click" (fn @onOpen @item)}}
          >{{@item.name}}</a></h2>
        <p class="vsmod-card__author">{{i18n
            "vsmod.by_author"
            author=@item.author
          }}</p>
        <p class="vsmod-card__summary">{{@item.summary}}</p>
        <div class="vsmod-card__tags">
          {{#each this.tags as |tag|}}
            {{#if tag.href}}<a
                class={{if tag.resolveOnServer "raw-link"}}
                href={{tag.href}}
              >{{tag.label}}</a>{{else}}<span>{{tag.label}}</span>{{/if}}
          {{/each}}
        </div>
        <div class="vsmod-card__stats">
          {{#if @item.modpack}}
            <span>{{i18n
                "vsmod.modpack.mods_count"
                count=@item.mod_count
              }}</span>
            <span>{{@item.game_version}}</span>
            <span>{{@item.version}}</span>
            <span>{{i18n
                "vsmod.modpack.downloads"
                count=@item.downloads
              }}</span>
            <span>{{i18n "vsmod.modpack.views" count=@item.views}}</span>
            {{#if this.updatedAt}}<span>{{i18n
                  "vsmod.updated_at"
                  date=this.updatedAt
                }}</span>{{/if}}
          {{else}}
            <span>{{i18n "vsmod.downloads_count" count=@item.downloads}}</span>
            <span>{{i18n
                "vsmod.official_comments_count"
                count=@item.comments
              }}</span>
          {{/if}}
          {{#if @item.topic_url}}<span>{{i18n
                "vsmod.local_replies_count"
                count=@item.local_replies
              }}</span>{{/if}}
        </div>
        {{#if @item.topic_unavailable}}<p class="vsmod-card__unavailable">{{i18n
              "vsmod.topic_unavailable"
            }}</p>{{/if}}
      </div>
    </article>
  </template>
}
