import { LightningElement, wire } from "lwc";
import { getObjectInfo, getPicklistValues } from "lightning/uiObjectInfoApi";
import BOUNDARY_APPLICATION_OBJECT from "@salesforce/schema/Boundary_Application__c";
import CRITICALITY_FIELD from "@salesforce/schema/Boundary_Application__c.Criticality__c";
import STATUS_FIELD from "@salesforce/schema/Boundary_Application__c.Status__c";
import searchDependencies from "@salesforce/apex/BoundarySearchController.searchDependencies";

export const SEARCH_DELAY_MS = 300;
const ALL_OPTION = { label: "All", value: "" };

const COLUMNS = [
  {
    label: "Boundary Application",
    fieldName: "applicationUrl",
    type: "url",
    sortable: true,
    typeAttributes: { label: { fieldName: "applicationName" }, target: "_self" }
  },
  { label: "Object", fieldName: "objectApiName", type: "text", sortable: true },
  { label: "Field", fieldName: "fieldDisplay", type: "text", sortable: true },
  {
    label: "Is Critical",
    fieldName: "isCritical",
    type: "boolean",
    sortable: true,
    initialWidth: 100
  },
  {
    label: "Operations",
    fieldName: "operationDisplay",
    type: "text",
    sortable: true
  },
  {
    label: "Criticality",
    fieldName: "criticality",
    type: "text",
    sortable: true,
    initialWidth: 110
  },
  {
    label: "Status",
    fieldName: "status",
    type: "text",
    sortable: true,
    initialWidth: 110
  }
];

// Sort url columns by their visible label.
const SORT_KEY = { applicationUrl: "applicationName" };

/**
 * One place to look up which Boundary Applications depend on a Salesforce object or field.
 * Partial, case-insensitive match on the object and field API names recorded in the tracker,
 * with optional Criticality, Status and Is Critical filters. Results come from
 * BoundarySearchController, which uses the same query service as every other impact check.
 */
export default class BoundarySearch extends LightningElement {
  objectName = "";
  fieldName = "";
  criticality = "";
  status = "";
  criticalOnly = false;

  rows = [];
  rowLimit;
  limitReached = false;
  hasSearched = false;
  isLoading = false;
  errorMessage;
  sortedBy;
  sortDirection = "asc";
  columns = COLUMNS;
  criticalityOptions = [ALL_OPTION];
  statusOptions = [ALL_OPTION];

  searchTimer;
  requestSequence = 0;

  @wire(getObjectInfo, { objectApiName: BOUNDARY_APPLICATION_OBJECT })
  objectInfo;

  @wire(getPicklistValues, {
    recordTypeId: "$objectInfo.data.defaultRecordTypeId",
    fieldApiName: CRITICALITY_FIELD
  })
  wiredCriticality({ data }) {
    if (data) {
      this.criticalityOptions = [
        ALL_OPTION,
        ...data.values.map(({ label, value }) => ({ label, value }))
      ];
    }
  }

  @wire(getPicklistValues, {
    recordTypeId: "$objectInfo.data.defaultRecordTypeId",
    fieldApiName: STATUS_FIELD
  })
  wiredStatus({ data }) {
    if (data) {
      this.statusOptions = [
        ALL_OPTION,
        ...data.values.map(({ label, value }) => ({ label, value }))
      ];
    }
  }

  disconnectedCallback() {
    clearTimeout(this.searchTimer);
  }

  get hasCriteria() {
    return Boolean(
      this.objectName.trim() ||
      this.fieldName.trim() ||
      this.criticality ||
      this.status ||
      this.criticalOnly
    );
  }

  get showPrompt() {
    return !this.hasCriteria;
  }

  get showEmptyState() {
    return (
      this.hasCriteria &&
      this.hasSearched &&
      !this.isLoading &&
      !this.errorMessage &&
      this.rows.length === 0
    );
  }

  get showResults() {
    return this.hasCriteria && !this.errorMessage && this.rows.length > 0;
  }

  get resultSummary() {
    const count = this.rows.length;
    const noun = count === 1 ? "dependency" : "dependencies";
    return this.limitReached
      ? `Showing the first ${this.rowLimit} recorded dependencies. Narrow the search to see the rest.`
      : `${count} recorded ${noun}. Searches return at most ${this.rowLimit} rows.`;
  }

  get sortedRows() {
    if (!this.sortedBy) {
      return this.rows;
    }
    const key = SORT_KEY[this.sortedBy] || this.sortedBy;
    const direction = this.sortDirection === "asc" ? 1 : -1;
    return [...this.rows].sort((left, right) => {
      const a = left[key] ?? "";
      const b = right[key] ?? "";
      if (a === b) {
        return 0;
      }
      return (a > b ? 1 : -1) * direction;
    });
  }

  handleObjectChange(event) {
    this.objectName = event.target.value || "";
    this.scheduleSearch();
  }

  handleFieldChange(event) {
    this.fieldName = event.target.value || "";
    this.scheduleSearch();
  }

  handleCriticalityChange(event) {
    this.criticality = event.detail.value;
    this.scheduleSearch();
  }

  handleStatusChange(event) {
    this.status = event.detail.value;
    this.scheduleSearch();
  }

  handleCriticalOnlyChange(event) {
    this.criticalOnly = event.target.checked;
    this.scheduleSearch();
  }

  handleClear() {
    clearTimeout(this.searchTimer);
    this.objectName = "";
    this.fieldName = "";
    this.criticality = "";
    this.status = "";
    this.criticalOnly = false;
    this.resetResults();
  }

  handleSort(event) {
    this.sortedBy = event.detail.fieldName;
    this.sortDirection = event.detail.sortDirection;
  }

  resetResults() {
    this.requestSequence += 1;
    this.rows = [];
    this.hasSearched = false;
    this.isLoading = false;
    this.errorMessage = undefined;
    this.limitReached = false;
  }

  // Debounce: wait until the user pauses typing before calling Apex.
  scheduleSearch() {
    clearTimeout(this.searchTimer);
    if (!this.hasCriteria) {
      this.resetResults();
      return;
    }
    // eslint-disable-next-line @lwc/lwc/no-async-operation
    this.searchTimer = setTimeout(() => this.runSearch(), SEARCH_DELAY_MS);
  }

  async runSearch() {
    // A slower earlier response must never overwrite a newer one.
    this.requestSequence += 1;
    const sequence = this.requestSequence;
    this.isLoading = true;
    this.errorMessage = undefined;
    try {
      const response = await searchDependencies({
        objectName: this.objectName.trim(),
        fieldName: this.fieldName.trim(),
        criticality: this.criticality || null,
        status: this.status || null,
        criticalOnly: this.criticalOnly
      });
      if (sequence !== this.requestSequence) {
        return;
      }
      this.rows = (response.rows || []).map((row) => ({
        ...row,
        applicationUrl: `/lightning/r/Boundary_Application__c/${row.applicationId}/view`,
        fieldDisplay: row.fieldApiName || "(object level, no fields recorded)",
        operationDisplay: row.operation
          ? row.operation.split(";").join(", ")
          : ""
      }));
      this.rowLimit = response.rowLimit;
      this.limitReached = response.limitReached;
    } catch (error) {
      if (sequence !== this.requestSequence) {
        return;
      }
      this.rows = [];
      this.errorMessage =
        error?.body?.message || "The search could not be completed.";
    } finally {
      if (sequence === this.requestSequence) {
        this.isLoading = false;
        this.hasSearched = true;
      }
    }
  }
}
