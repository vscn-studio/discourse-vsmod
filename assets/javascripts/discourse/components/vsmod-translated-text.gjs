import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import PostCookedHtml from "discourse/components/post/cooked-html";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";

export default class VsmodTranslatedText extends Component {
  @tracked loading = false;

  get part() {
    return this.args.post.vsmod.translation?.parts[this.args.partId];
  }

  get translation() {
    return this.args.nativeTranslation || this.part?.cooked;
  }

  get hasTranslation() {
    return (
      this.translation && this.translation.trim() !== this.args.original?.trim()
    );
  }

  get canTranslate() {
    return (
      !this.translation &&
      this.part &&
      this.args.post.vsmod.translation?.can_request
    );
  }

  @action
  async translate() {
    if (this.loading) {
      return;
    }
    const { post, partId } = this.args;
    const project = post.vsmod;
    const { digest } = this.part;
    const { locale } = project.translation;
    this.loading = true;
    try {
      const { cooked } = await ajax(
        `/moddb/projects/${project.asset_id}/translation.json`,
        {
          type: "POST",
          data: { part: partId, digest },
        }
      );
      const current = post.vsmod.translation;
      if (
        current?.locale === locale &&
        current.parts[partId]?.digest === digest
      ) {
        post.set("vsmod", {
          ...post.vsmod,
          translation: {
            ...current,
            parts: { ...current.parts, [partId]: { digest, cooked } },
          },
        });
      }
    } catch (error) {
      popupAjaxError(error);
    } finally {
      this.loading = false;
    }
  }

  <template>
    {{#if this.hasTranslation}}
      {{#if @original}}
        <details class="vsmod-original">
          <summary>{{i18n "vsmod.show_original"}}</summary>
          <PostCookedHtml @post={{@post}} @cooked={{@original}} />
        </details>
      {{/if}}
    {{/if}}
    {{#if this.canTranslate}}
      <DButton
        @label="vsmod.translate_content"
        @action={{this.translate}}
        @isLoading={{this.loading}}
      />
    {{/if}}
    <PostCookedHtml
      @post={{@post}}
      @cooked={{if this.hasTranslation this.translation @original}}
      @decoratorState={{@decoratorState}}
    />
  </template>
}
