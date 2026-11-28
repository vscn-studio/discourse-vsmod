import Component from "@glimmer/component";
import { action } from "@ember/object";
import { service } from "@ember/service";
import VsmodEmailTest from "discourse/plugins/discourse-vsmod/discourse/components/vsmod-test-email-form";

export default class VsmodEmailTestAction extends Component {
  @service modal;

  @action
  openTestEmail() {
    this.modal.show(VsmodEmailTest);
  }

  <template>
    <@actions.Default
      @label="vsmod.test_email"
      @action={{this.openTestEmail}}
    />
  </template>
}
