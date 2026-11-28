import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import ComboBox from "discourse/select-kit/components/combo-box";
import { selectKitOptions } from "discourse/select-kit/components/select-kit";

@selectKitOptions({
  clearable: true,
  filterable: true,
  none: "vsmod.modpack.search_mods",
  filterPlaceholder: "vsmod.modpack.search_mods",
})
export default class VsmodModChooser extends ComboBox {
  search(filter) {
    return ajax("/moddb/modpacks/mods.json", { data: { q: filter } })
      .then((result) => result.mods)
      .catch((error) => {
        popupAjaxError(error);
        return [];
      });
  }
}
