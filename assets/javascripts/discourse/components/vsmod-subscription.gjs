import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { hash } from "@ember/helper";
import { action } from "@ember/object";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import ComboBox from "discourse/select-kit/components/combo-box";
import { i18n } from "discourse-i18n";

export default class VsmodSubscription extends Component {
  @tracked saving = false;

  get subscription() {
    return this.args.outletArgs.topic.vsmod_subscription;
  }

  get choices() {
    return [
      { id: 0, name: i18n("vsmod.follow_none"), icon: "far-star" },
      { id: 1, name: i18n("vsmod.follow_silent"), icon: "star" },
      { id: 2, name: i18n("vsmod.follow_notifications"), icon: "bell" },
      { id: 3, name: i18n("vsmod.follow_email"), icon: "envelope" },
    ];
  }

  @action
  async change(level) {
    if (this.saving) {
      return;
    }
    this.saving = true;
    try {
      const result = await ajax(
        `/moddb/projects/${this.subscription.asset_id}/subscription.json`,
        { type: "PUT", data: { level } }
      );
      this.args.outletArgs.topic.set("vsmod_subscription", {
        ...this.subscription,
        level: result.level,
      });
    } catch (error) {
      popupAjaxError(error);
    } finally {
      this.saving = false;
    }
  }

  <template>
    {{#if this.subscription}}
      <div class="vsmod-subscription">
        <label for="vsmod-follow-level">{{i18n "vsmod.mod_updates"}}</label>
        <ComboBox
          @id="vsmod-follow-level"
          @content={{this.choices}}
          @value={{this.subscription.level}}
          @onChange={{this.change}}
          @options={{hash disabled=this.saving filterable=false}}
        />
      </div>
    {{/if}}
  </template>
}
