import { apiInitializer } from "discourse/lib/api";
import { i18n } from "discourse-i18n";
import VsmodModpackComposer from "../components/vsmod-modpack-composer";
import VsmodModpackTopic from "../components/vsmod-modpack-topic";
import VsmodSubscription from "../components/vsmod-subscription";
import VsmodTopic from "../components/vsmod-topic";

export default apiInitializer((api) => {
  if (!api.container.lookup("service:site-settings").vsmod_enabled) {
    return;
  }
  api.addTrackedPostProperties("vsmod");
  api.addTrackedPostProperties("vsmod_modpack");
  api.addTrackedPostProperties("vsmod_modpack_stats");
  api.serializeOnCreate("vsmod_manifest", "vsmodManifest");
  api.serializeOnUpdate("vsmod_manifest", "vsmodManifest");
  api.serializeToDraft("vsmod_manifest", "vsmodManifest");
  api.onAppEvent("composer:open", ({ model }) => {
    if (
      model.editingFirstPost &&
      model.post?.vsmod_modpack &&
      !model.vsmodManifest
    ) {
      model.set("vsmodManifest", JSON.stringify(model.post.vsmod_modpack));
    }
  });
  api.renderInOutlet("composer-fields", VsmodModpackComposer);
  api.renderInOutlet("post-content-cooked-html", VsmodModpackTopic);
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
