import { createElement } from "lwc";
import BoundaryRelatedFieldMappings from "c/boundaryRelatedFieldMappings";
import getRelatedFieldMappings from "@salesforce/apex/BoundaryRelatedDataController.getRelatedFieldMappings";
import { refreshApex } from "@salesforce/apex";

jest.mock(
  "@salesforce/apex/BoundaryRelatedDataController.getRelatedFieldMappings",
  () => {
    const { createApexTestWireAdapter } = require("@salesforce/sfdx-lwc-jest");
    return { default: createApexTestWireAdapter(jest.fn()) };
  },
  { virtual: true }
);
jest.mock(
  "@salesforce/apex",
  () => ({ refreshApex: jest.fn(() => Promise.resolve()) }),
  { virtual: true }
);

const ROWS = [
  {
    id: "a03000000000001AAA",
    name: "FM-0001",
    fieldApiName: "Name",
    isCritical: true,
    objectApiName: "Account",
    objectMappingId: "a02000000000001AAA",
    objectMappingName: "OM-0001",
    operation: "Read"
  },
  {
    id: "a03000000000002AAA",
    name: "FM-0002",
    fieldApiName: "Email",
    isCritical: true,
    objectApiName: "Contact",
    objectMappingId: "a02000000000002AAA",
    objectMappingName: "OM-0002",
    operation: "Upsert"
  },
  {
    id: "a03000000000003AAA",
    name: "FM-0003",
    fieldApiName: "Industry",
    isCritical: false,
    objectApiName: "Account",
    objectMappingId: "a02000000000001AAA",
    objectMappingName: "OM-0001",
    operation: "Read"
  }
];

// Waits one macrotask so wire emits and re-renders settle.
// eslint-disable-next-line @lwc/lwc/no-async-operation
const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

function createList(recordId = "a01000000000001AAA") {
  const element = createElement("c-boundary-related-field-mappings", {
    is: BoundaryRelatedFieldMappings
  });
  element.recordId = recordId;
  document.body.appendChild(element);
  return element;
}

describe("c-boundary-related-field-mappings", () => {
  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.clearAllMocks();
  });

  it("shows a spinner until data arrives", async () => {
    const element = createList();
    await flushPromises();

    expect(
      element.shadowRoot.querySelector("lightning-spinner")
    ).not.toBeNull();
    expect(getRelatedFieldMappings.getLastConfig()).toEqual({
      recordId: "a01000000000001AAA"
    });
  });

  it("renders every grandchild Field Mapping in server order with record links", async () => {
    const element = createList();
    getRelatedFieldMappings.emit({
      scope: "application",
      rows: ROWS,
      rowLimit: 1000,
      limitReached: false
    });
    await flushPromises();

    const table = element.shadowRoot.querySelector("lightning-datatable");
    expect(table.data.map((row) => row.fieldApiName)).toEqual([
      "Name",
      "Email",
      "Industry"
    ]);
    expect(table.data[0].recordUrl).toBe(
      "/lightning/r/Field_Mapping__c/a03000000000001AAA/view"
    );
    expect(table.data[0].objectMappingUrl).toBe(
      "/lightning/r/Object_Mapping__c/a02000000000001AAA/view"
    );
    expect(table.columns.map((column) => column.label)).toEqual([
      "Field Mapping",
      "Object",
      "Field",
      "Is Critical",
      "External Field",
      "Object Mapping"
    ]);
    expect(element.shadowRoot.querySelector("lightning-card").title).toBe(
      "All Field Mappings (3)"
    );
  });

  it("sorts by the clicked column and by label for link columns", async () => {
    const element = createList();
    getRelatedFieldMappings.emit({
      scope: "application",
      rows: ROWS,
      rowLimit: 1000,
      limitReached: false
    });
    await flushPromises();

    const table = element.shadowRoot.querySelector("lightning-datatable");
    table.dispatchEvent(
      new CustomEvent("sort", {
        detail: { fieldName: "fieldApiName", sortDirection: "asc" }
      })
    );
    await flushPromises();
    expect(table.data.map((row) => row.fieldApiName)).toEqual([
      "Email",
      "Industry",
      "Name"
    ]);

    table.dispatchEvent(
      new CustomEvent("sort", {
        detail: { fieldName: "recordUrl", sortDirection: "desc" }
      })
    );
    await flushPromises();
    expect(table.data.map((row) => row.name)).toEqual([
      "FM-0003",
      "FM-0002",
      "FM-0001"
    ]);
    expect(table.sortedBy).toBe("recordUrl");
    expect(table.sortedDirection).toBe("desc");
  });

  it("uses a sibling title and empty message on a Field Mapping", async () => {
    const element = createList("a03000000000001AAA");
    getRelatedFieldMappings.emit({
      scope: "siblings",
      rows: [],
      rowLimit: 1000,
      limitReached: false
    });
    await flushPromises();

    expect(element.shadowRoot.querySelector("lightning-card").title).toBe(
      "Other Field Mappings on this Object Mapping (0)"
    );
    expect(element.shadowRoot.textContent).toContain(
      "This is the only Field Mapping on its Object Mapping."
    );
    expect(element.shadowRoot.querySelector("lightning-datatable")).toBeNull();
  });

  it("tells the user when the row limit was reached", async () => {
    const element = createList();
    getRelatedFieldMappings.emit({
      scope: "application",
      rows: ROWS,
      rowLimit: 3,
      limitReached: true
    });
    await flushPromises();

    expect(element.shadowRoot.querySelector("lightning-card").title).toBe(
      "All Field Mappings (3+)"
    );
    expect(element.shadowRoot.textContent).toContain(
      "Showing the first 3 Field Mappings."
    );
  });

  it("shows the server error message", async () => {
    const element = createList();
    getRelatedFieldMappings.error({
      message: "You do not have permission to view Field Mappings."
    });
    await flushPromises();

    expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toBe(
      "You do not have permission to view Field Mappings."
    );
  });

  it("refreshes the wired data on demand", async () => {
    const element = createList();
    getRelatedFieldMappings.emit({
      scope: "objectMapping",
      rows: ROWS,
      rowLimit: 1000,
      limitReached: false
    });
    await flushPromises();

    element.shadowRoot.querySelector("lightning-button-icon").click();
    await flushPromises();

    expect(refreshApex).toHaveBeenCalledTimes(1);
    expect(element.shadowRoot.querySelector("lightning-card").title).toBe(
      "Field Mappings (3)"
    );
  });
});
