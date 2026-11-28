import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { action } from "@ember/object";
import DMenu from "discourse/float-kit/components/d-menu";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import { eq } from "discourse/truth-helpers";
import DButton from "discourse/ui-kit/d-button";
import DDropdownMenu from "discourse/ui-kit/d-dropdown-menu";
import dConcatClass from "discourse/ui-kit/helpers/d-concat-class";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";

const SubscriptionTrigger = <template>
  <button
    type="button"
    class="btn btn-default btn-icon-text"
    title={{i18n "vsmod.mod_updates"}}
    disabled={{@saving}}
    ...attributes
  >
    {{dIcon @selected.icon}}
    <span class="d-button-label">{{@selected.name}}</span>
    {{dIcon "angle-down" class="notifications-tracking-btn__caret"}}
  </button>
</template>;

export default class VsmodSubscription extends Component {
  @tracked saving = false;

  get subscription() {
    return this.args.outletArgs.topic.vsmod_subscription;
  }

  get choices() {
    return [
      {
        id: 3,
        name: i18n("vsmod.follow_email"),
        description: i18n("vsmod.follow_email_description"),
        icon: "envelope",
      },
      {
        id: 2,
        name: i18n("vsmod.follow_notifications"),
        description: i18n("vsmod.follow_notifications_description"),
        icon: "bell",
      },
      {
        id: 1,
        name: i18n("vsmod.follow_silent"),
        description: i18n("vsmod.follow_silent_description"),
        icon: "star",
      },
      {
        id: 0,
        name: i18n("vsmod.follow_none"),
        description: i18n("vsmod.follow_none_description"),
        icon: "far-star",
      },
    ];
  }

  get selected() {
    return (
      this.choices.find((choice) => choice.id === this.subscription.level) ??
      this.choices.at(-1)
    );
  }

  @action
  registerMenu(api) {
    this.menu = api;
  }

  @action
  async change(level) {
    if (this.saving) {
      return;
    }
    this.saving = true;
    try {
      await this.menu.close({ focusTrigger: true });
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
      <div class="vsmod-subscription topic-notifications-button">
        <p class="reason">
          <DMenu
            @identifier="vsmod-subscription"
            @modalForMobile={{true}}
            @triggerClass="btn-default btn-icon notifications-tracking-trigger-btn"
            @contentClass="notifications-tracking-content"
            @onRegisterApi={{this.registerMenu}}
            @title={{i18n "vsmod.mod_updates"}}
            @autofocus={{false}}
            @triggerComponent={{component
              SubscriptionTrigger
              selected=this.selected
              saving=this.saving
            }}
          >
            <:content>
              <DDropdownMenu as |dropdown|>
                {{#each this.choices as |choice|}}
                  <dropdown.item>
                    <DButton
                      class={{dConcatClass
                        "notifications-tracking-btn"
                        (if (eq choice.id this.subscription.level) "-selected")
                      }}
                      @action={{fn this.change choice.id}}
                      @disabled={{this.saving}}
                      data-level-id={{choice.id}}
                    >
                      <div class="notifications-tracking-btn__icons">{{dIcon
                          choice.icon
                        }}</div>
                      <div class="notifications-tracking-btn__texts">
                        <span
                          class="notifications-tracking-btn__label"
                        >{{choice.name}}</span>
                        <span
                          class="notifications-tracking-btn__description"
                        >{{choice.description}}</span>
                      </div>
                    </DButton>
                  </dropdown.item>
                {{/each}}
              </DDropdownMenu>
            </:content>
          </DMenu>
          <span class="text">{{this.selected.description}}</span>
        </p>
      </div>
    {{/if}}
  </template>
}
