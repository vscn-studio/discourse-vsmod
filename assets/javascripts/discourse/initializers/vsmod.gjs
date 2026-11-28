import { apiInitializer } from "discourse/lib/api";
import { i18n } from "discourse-i18n";
import VsmodSubscription from "../components/vsmod-subscription";
import VsmodEmailTest from "../components/vsmod-test-email-form";
import VsmodTopic from "../components/vsmod-topic";

export default apiInitializer((api) => {
  if (!api.container.lookup("service:site-settings").vsmod_enabled) {
    return;
  }
  api.addTrackedPostProperties("vsmod");
  api.addSaveableUserOption("vsmod_daily_email", { page: "emails" });
  api.registerPluginHeaderActionComponent("discourse-vsmod", VsmodEmailTest);
  api.renderInOutlet("after-topic-footer-main-buttons", VsmodSubscription);
  api.replaceIcon("notification.vsmod_update", "cubes");
  api.addCommunitySectionLink({
    name: "vsmod-library",
    route: "moddb",
    title: i18n("vsmod.title"),
    text: i18n("vsmod.sidebar_title"),
    icon: "cubes",
  });
  api.renderInOutlet("post-content-cooked-html", VsmodTopic);
});
