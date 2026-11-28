import { apiInitializer } from "discourse/lib/api";
import { i18n } from "discourse-i18n";
import VsmodTopic from "../components/vsmod-topic";

export default apiInitializer((api) => {
  if (!api.container.lookup("service:site-settings").vsmod_enabled) {
    return;
  }
  api.addTrackedPostProperties("vsmod");
  api.addCommunitySectionLink({
    name: "vsmod-library",
    route: "moddb",
    title: i18n("vsmod.title"),
    text: i18n("vsmod.title"),
    icon: "cubes",
  });
  api.renderInOutlet("post-content-cooked-html", VsmodTopic);
});
