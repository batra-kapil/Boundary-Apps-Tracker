import { LightningElement, api, wire } from "lwc";
import { refreshApex } from "@salesforce/apex";
import getRelatedFieldMappings from "@salesforce/apex/BoundaryRelatedDataController.getRelatedFieldMappings";

const TITLES = {
  application: "All Field Mappings",
  objectMapping: "Field Mappings",
  siblings: "Other Field Mappings on this Object Mapping"
};

const EMPTY_MESSAGES = {
  application:
    "No Field Mappings are recorded under this application's Object Mappings.",
  objectMapping: "No Field Mappings are recorded for this Object Mapping.",
  siblings: "This is the only Field Mapping on its Object Mapping."
};

const COLUMNS = [
  {
    label: "Field Mapping",
    fieldName: "recordUrl",
    type: "url",
    sortable: true,
    typeAttributes: { label: { fieldName: "name" }, target: "_self" },
    initialWidth: 120
  },
  { label: "Object", fieldName: "objectApiName", type: "text", sortable: true },
  { label: "Field", fieldName: "fieldApiName", type: "text", sortable: true },
  {
    label: "Is Critical",
    fieldName: "isCritical",
    type: "boolean",
    sortable: true,
    initialWidth: 100
  },
  {
    label: "External Field",
    fieldName: "externalSystemFieldName",
    type: "text",
    sortable: true
  },
  {
    label: "Object Mapping",
    fieldName: "objectMappingUrl",
    type: "url",
    sortable: true,
    typeAttributes: {
      label: { fieldName: "objectMappingName" },
      target: "_self"
    },
    initialWidth: 130
  }
];

// Sorting on a url column should sort by the visible label, not the URL.
const SORT_KEY = { recordUrl: "name", objectMappingUrl: "objectMappingName" };

/**
 * Shows Field Mappings related to the current record: every Field Mapping under a Boundary
 * Application (a grandchild a standard related list cannot show), the Field Mappings of an
 * Object Mapping, or the siblings of a Field Mapping. Critical fields come first.
 */
export default class BoundaryRelatedFieldMappings extends LightningElement {
  @api recordId;

  columns = COLUMNS;
  sortedBy;
  sortDirection = "asc";
  wiredResult;
  result;
  errorMessage;
  isRefreshing = false;

  @wire(getRelatedFieldMappings, { recordId: "$recordId" })
  wiredFieldMappings(response) {
    this.wiredResult = response;
    const { data, error } = response;
    if (data) {
      this.result = data;
      this.errorMessage = undefined;
    } else if (error) {
      this.result = undefined;
      this.errorMessage =
        error?.body?.message || "Field Mappings could not be loaded.";
    }
  }

  get isLoading() {
    return !this.result && !this.errorMessage;
  }

  get rows() {
    const rows = (this.result?.rows || []).map((row) => ({
      ...row,
      recordUrl: `/lightning/r/Field_Mapping__c/${row.id}/view`,
      objectMappingUrl: `/lightning/r/Object_Mapping__c/${row.objectMappingId}/view`
    }));
    if (!this.sortedBy) {
      return rows;
    }
    const key = SORT_KEY[this.sortedBy] || this.sortedBy;
    const direction = this.sortDirection === "asc" ? 1 : -1;
    return [...rows].sort((left, right) => {
      const a = left[key] ?? "";
      const b = right[key] ?? "";
      if (a === b) {
        return 0;
      }
      return (a > b ? 1 : -1) * direction;
    });
  }

  get hasRows() {
    return this.rows.length > 0;
  }

  get showEmptyState() {
    return Boolean(this.result) && !this.hasRows;
  }

  get title() {
    const base = TITLES[this.result?.scope] || "Field Mappings";
    return this.result
      ? `${base} (${this.rows.length}${this.result.limitReached ? "+" : ""})`
      : base;
  }

  get emptyMessage() {
    return EMPTY_MESSAGES[this.result?.scope] || EMPTY_MESSAGES.objectMapping;
  }

  get limitMessage() {
    return this.result?.limitReached
      ? `Showing the first ${this.result.rowLimit} Field Mappings. Use Boundary Search or the Dependencies by Object and Field report to see the rest.`
      : undefined;
  }

  handleSort(event) {
    this.sortedBy = event.detail.fieldName;
    this.sortDirection = event.detail.sortDirection;
  }

  async handleRefresh() {
    this.isRefreshing = true;
    try {
      await refreshApex(this.wiredResult);
    } finally {
      this.isRefreshing = false;
    }
  }
}
