import Component from "@glimmer/component";
import { service } from "@ember/service";
import PreferenceCheckbox from "discourse/components/preference-checkbox";
import { i18n } from "discourse-i18n";

export default class VsmodDailyPreference extends Component {
  @service siteSettings;

  <template>
    {{#if this.siteSettings.vsmod_enabled}}
      {{#if this.siteSettings.vsmod_daily_email_enabled}}
        <div class="control-group vsmod-daily-preference">
          <h3>{{i18n "vsmod.title"}}</h3>
          <PreferenceCheckbox
            @checked={{@outletArgs.model.user_option.vsmod_daily_email}}
            @labelKey="vsmod.daily_email"
          />
          <p class="control-instructions">{{i18n "vsmod.daily_email_hint"}}</p>
        </div>
      {{/if}}
    {{/if}}
  </template>
}
