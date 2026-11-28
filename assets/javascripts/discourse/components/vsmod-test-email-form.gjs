import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { cancel, later } from "@ember/runloop";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import getURL from "discourse/lib/get-url";
import DButton from "discourse/ui-kit/d-button";
import DModal from "discourse/ui-kit/d-modal";
import I18n, { i18n } from "discourse-i18n";

export default class VsmodEmailTest extends Component {
  @tracked email = "";
  @tracked sending = false;
  @tracked status = "";
  @tracked failed = false;

  logsUrl = getURL("/logs");
  emailLogsUrl = getURL("/admin/email-logs");
  sidekiqUrl = getURL("/sidekiq");

  willDestroy() {
    cancel(this.pollTimer);
    super.willDestroy(...arguments);
  }

  @action
  changeEmail(event) {
    this.email = event.target.value;
  }

  @action
  async send(event) {
    event.preventDefault();
    this.sending = true;
    this.status = "";
    this.failed = false;
    try {
      const result = await ajax("/moddb/admin/test-email.json", {
        type: "POST",
        data: {
          email: this.email,
          locale: I18n.currentLocale(),
        },
      });
      this.status = i18n("vsmod.test_email_queued");
      this.pollStatus(result.token);
    } catch (error) {
      popupAjaxError(error);
      this.sending = false;
    }
  }

  async pollStatus(token) {
    try {
      const result = await ajax(`/moddb/admin/test-email/${token}.json`);
      if (this.isDestroying || this.isDestroyed) {
        return;
      }
      if (result.status === "queued") {
        this.pollTimer = later(this, () => this.pollStatus(token), 3000);
      } else {
        this.failed = result.status !== "sent";
        this.status = this.failed
          ? i18n("vsmod.test_email_failed")
          : i18n("vsmod.test_email_sent");
        if (this.failed && result.stage && result.error_class) {
          this.status = i18n("vsmod.test_email_failed_detail", {
            stage: i18n(`vsmod.test_email_stages.${result.stage}`),
            error: result.error_class,
          });
        }
        this.sending = false;
      }
    } catch {
      this.status = i18n("vsmod.test_email_failed");
      this.failed = true;
      this.sending = false;
    }
  }

  <template>
    <DModal @title={{i18n "vsmod.test_email"}} @closeModal={{@closeModal}}>
      <:body>
        <form class="vsmod-email-test" {{on "submit" this.send}}>
          <label for="vsmod-test-email">{{i18n "vsmod.test_email"}}</label>
          <div class="vsmod-email-test__controls">
            <input
              id="vsmod-test-email"
              type="email"
              required
              value={{this.email}}
              {{on "input" this.changeEmail}}
            />
            <DButton
              @type="submit"
              @label="vsmod.send_test"
              @isLoading={{this.sending}}
              @disabled={{this.sending}}
              class="btn-default"
            />
          </div>
          {{#if this.status}}<p role="status">{{this.status}}</p>{{/if}}
          {{#if this.failed}}
            <p class="vsmod-email-test__logs">
              <a
                href={{this.logsUrl}}
                target="_blank"
                rel="noopener noreferrer"
              >{{i18n "vsmod.error_logs"}}</a>
              <a
                href={{this.emailLogsUrl}}
                target="_blank"
                rel="noopener noreferrer"
              >{{i18n "vsmod.email_logs"}}</a>
              <a
                href={{this.sidekiqUrl}}
                target="_blank"
                rel="noopener noreferrer"
              >{{i18n "vsmod.background_jobs"}}</a>
            </p>
          {{/if}}
        </form>
      </:body>
    </DModal>
  </template>
}
