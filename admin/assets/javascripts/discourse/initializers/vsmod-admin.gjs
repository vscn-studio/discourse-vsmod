import { apiInitializer } from "discourse/lib/api";
import VsmodEmailTestAction from "discourse/plugins/discourse-vsmod/admin/components/vsmod-email-test-action";

export default apiInitializer((api) => {
  api.registerPluginHeaderActionComponent(
    "discourse-vsmod",
    VsmodEmailTestAction
  );
});
