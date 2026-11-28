import { apiInitializer } from "discourse/lib/api";
import { i18n } from "discourse-i18n";
import VsmodSubscription from "../components/vsmod-subscription";
import VsmodTopic from "../components/vsmod-topic";

export default apiInitializer((api) => {
  if (!api.container.lookup("service:site-settings").vsmod_enabled) {
    return;
  }
  api.addTrackedPostProperties("vsmod");
  api.addTrackedTopicProperties("vsmod_subscription");
  api.addSaveableUserOption("vsmod_daily_email", { page: "emails" });
  api.renderInOutlet("after-topic-footer-buttons", VsmodSubscription);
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
