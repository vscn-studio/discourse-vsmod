import { array } from "@ember/helper";
import VsmodCatalog from "../components/vsmod-catalog";

export default <template>
  {{#each (array @controller.filterData) key="@identity" as |filterData|}}
    <VsmodCatalog
      @model={{@controller.model}}
      @filterData={{filterData}}
      @pendingAsset={{@controller.open}}
      @applyFilters={{@controller.applyFilters}}
      @changePage={{@controller.changePage}}
      @retry={{@controller.retry}}
    />
  {{/each}}
</template>
