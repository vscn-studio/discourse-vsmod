import Component from "@glimmer/component";
import { on } from "@ember/modifier";
import { service } from "@ember/service";
import { trustHTML } from "@ember/template";
import { sanitize } from "discourse/lib/text";
import DModal from "discourse/ui-kit/d-modal";
import DModalCancel from "discourse/ui-kit/d-modal-cancel";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";

export default class VsmodDownloadNotice extends Component {
  @service siteSettings;

  get notice() {
    return sanitize(
      this.siteSettings.vsmod_download_notice_html ||
        i18n("vsmod.download_notice_default")
    );
  }

  get supportUrl() {
    const value = this.siteSettings.vsmod_download_support_url?.trim();
    try {
      const url = new URL(value);
      if (
        ["https:", "http:"].includes(url.protocol) &&
        !url.username &&
        !url.password
      ) {
        return url.href;
      }
    } catch {
      return null;
    }
    return null;
  }

  <template>
    <DModal
      @title={{i18n "vsmod.download_notice"}}
      @closeModal={{@closeModal}}
      class="vsmod-download-notice"
    >
      <:body>
        <p
          class="vsmod-download-notice__filename"
        >{{@model.release.filename}}</p>
        {{#if this.notice}}
          <div class="vsmod-download-notice__copy">{{trustHTML
              this.notice
            }}</div>
        {{/if}}
        {{#if this.supportUrl}}
          <a
            class="btn btn-default vsmod-download-notice__support"
            href={{this.supportUrl}}
            target="_blank"
            rel="noopener noreferrer"
          >{{i18n "vsmod.support"}}</a>
        {{/if}}
      </:body>
      <:footer>
        <a
          class="btn btn-primary"
          href={{@model.release.download_url}}
          rel="noopener noreferrer"
          {{on "click" @closeModal}}
        >{{dIcon "download"}}<span class="d-button-label">{{i18n
              "vsmod.continue_download"
            }}</span></a>
        <DModalCancel @close={{@closeModal}} />
      </:footer>
    </DModal>
  </template>
}
