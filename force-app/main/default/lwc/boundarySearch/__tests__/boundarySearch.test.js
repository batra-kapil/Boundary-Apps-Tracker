import { createElement } from "lwc";
import BoundarySearch, { SEARCH_DELAY_MS } from "c/boundarySearch";
import searchDependencies from "@salesforce/apex/BoundarySearchController.searchDependencies";
import { getObjectInfo, getPicklistValues } from "lightning/uiObjectInfoApi";

jest.mock(
  "@salesforce/apex/BoundarySearchController.searchDependencies",
  () => ({ default: jest.fn() }),
  { virtual: true }
);

const RESPONSE = {
  rowLimit: 500,
  limitReached: false,
  rows: [
    {
      rowKey: "fm1",
      applicationId: "a01000000000001AAA",
      applicationName: "NetSuite ERP",
      objectApiName: "Account",
      fieldApiName: "Industry",
      isCritical: true,
      operation: "Read;Upsert",
      criticality: "High",
      status: "Active"
    },
    {
      rowKey: "om2",
      applicationId: "a01000000000002AAA",
      applicationName: "Marketo",
      objectApiName: "Account",
      fieldApiName: null,
      isCritical: null,
      operation: "Read",
      criticality: "Medium",
      status: "Active"
    }
  ]
};

function createSearch() {
  const element = createElement("c-boundary-search", { is: BoundarySearch });
  document.body.appendChild(element);
  return element;
}

function byId(element, id) {
  return element.shadowRoot.querySelector(`[data-id="${id}"]`);
}

function type(element, id, value) {
  const input = byId(element, id);
  input.value = value;
  input.dispatchEvent(new CustomEvent("change"));
}

// Lets the debounce timer fire, then the Apex promise resolve and the template re-render.
async function settle() {
  jest.advanceTimersByTime(SEARCH_DELAY_MS);
  // Several microtask turns: Apex promise, finally block, then re-render.
  await Promise.resolve();
  await Promise.resolve();
  await Promise.resolve();
  await Promise.resolve();
  await Promise.resolve();
}

describe("c-boundary-search", () => {
  beforeEach(() => {
    jest.useFakeTimers();
    searchDependencies.mockResolvedValue(RESPONSE);
  });

  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.clearAllMocks();
    jest.useRealTimers();
  });

  it("prompts for input and does not call Apex before the user types", () => {
    const element = createSearch();

    expect(element.shadowRoot.textContent).toContain(
      "Type an object or field name, or choose a filter"
    );
    expect(searchDependencies).not.toHaveBeenCalled();
  });

  it("debounces typing into a single search with trimmed terms", async () => {
    const element = createSearch();
    type(element, "object", "Acc");
    jest.advanceTimersByTime(SEARCH_DELAY_MS - 50);
    type(element, "object", " Account ");
    await settle();

    expect(searchDependencies).toHaveBeenCalledTimes(1);
    expect(searchDependencies).toHaveBeenCalledWith({
      objectName: "Account",
      fieldName: "",
      criticality: null,
      status: null,
      criticalOnly: false
    });
  });

  it("renders results with app links, readable operations and object-level rows", async () => {
    const element = createSearch();
    type(element, "object", "Account");
    await settle();

    const table = element.shadowRoot.querySelector("lightning-datatable");
    expect(table.columns.map((column) => column.label)).toEqual([
      "Boundary Application",
      "Object",
      "Field",
      "Is Critical",
      "Operations",
      "Criticality",
      "Status"
    ]);
    expect(table.data[0].applicationUrl).toBe(
      "/lightning/r/Boundary_Application__c/a01000000000001AAA/view"
    );
    expect(table.data[0].operationDisplay).toBe("Read, Upsert");
    expect(table.data[1].fieldDisplay).toBe(
      "(object level, no fields recorded)"
    );
    expect(byId(element, "summary").textContent).toContain(
      "2 recorded dependencies. Searches return at most 500 rows."
    );
  });

  it("sends the field name and every filter", async () => {
    const element = createSearch();
    type(element, "object", "Account");
    type(element, "field", "Industry");
    byId(element, "criticality").dispatchEvent(
      new CustomEvent("change", { detail: { value: "High" } })
    );
    byId(element, "status").dispatchEvent(
      new CustomEvent("change", { detail: { value: "Active" } })
    );
    const checkbox = byId(element, "critical-only");
    checkbox.checked = true;
    checkbox.dispatchEvent(new CustomEvent("change"));
    await settle();

    expect(searchDependencies).toHaveBeenCalledTimes(1);
    expect(searchDependencies).toHaveBeenCalledWith({
      objectName: "Account",
      fieldName: "Industry",
      criticality: "High",
      status: "Active",
      criticalOnly: true
    });
  });

  it("passes wildcard characters through unchanged for the server to escape", async () => {
    const element = createSearch();
    type(element, "field", "100%_x");
    await settle();

    expect(searchDependencies.mock.calls[0][0].fieldName).toBe("100%_x");
  });

  it("shows No recorded dependency when nothing matches", async () => {
    searchDependencies.mockResolvedValue({
      rowLimit: 500,
      limitReached: false,
      rows: []
    });
    const element = createSearch();
    type(element, "object", "Nothing_Here__c");
    await settle();

    expect(byId(element, "empty-state").textContent).toContain(
      "No recorded dependency"
    );
    expect(element.shadowRoot.querySelector("lightning-datatable")).toBeNull();
  });

  it("explains when the row limit was reached", async () => {
    searchDependencies.mockResolvedValue({ ...RESPONSE, limitReached: true });
    const element = createSearch();
    type(element, "object", "a");
    await settle();

    expect(byId(element, "summary").textContent).toContain(
      "Showing the first 500 recorded dependencies."
    );
  });

  it("shows the server error message", async () => {
    searchDependencies.mockRejectedValue({
      body: { message: '"Extreme" is not a valid Criticality value.' }
    });
    const element = createSearch();
    type(element, "object", "Account");
    await settle();

    expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toBe(
      '"Extreme" is not a valid Criticality value.'
    );
  });

  it("ignores a slower response that arrives after a newer search", async () => {
    let resolveFirst;
    searchDependencies
      .mockImplementationOnce(
        () =>
          new Promise((resolve) => {
            resolveFirst = resolve;
          })
      )
      .mockResolvedValueOnce({
        rowLimit: 500,
        limitReached: false,
        rows: [RESPONSE.rows[1]]
      });
    const element = createSearch();
    type(element, "object", "Acc");
    await settle();
    type(element, "object", "Account");
    await settle();
    resolveFirst(RESPONSE);
    await settle();

    expect(
      element.shadowRoot.querySelector("lightning-datatable").data
    ).toHaveLength(1);
  });

  it("sorts rows by the clicked column", async () => {
    const element = createSearch();
    type(element, "object", "Account");
    await settle();

    const table = element.shadowRoot.querySelector("lightning-datatable");
    table.dispatchEvent(
      new CustomEvent("sort", {
        detail: { fieldName: "applicationUrl", sortDirection: "asc" }
      })
    );
    await settle();

    expect(
      element.shadowRoot
        .querySelector("lightning-datatable")
        .data.map((row) => row.applicationName)
    ).toEqual(["Marketo", "NetSuite ERP"]);
  });

  it("clears terms and results, and an emptied input returns to the prompt", async () => {
    const element = createSearch();
    type(element, "object", "Account");
    await settle();
    type(element, "object", "");
    await settle();
    expect(element.shadowRoot.textContent).toContain(
      "Type an object or field name"
    );

    type(element, "object", "Account");
    await settle();
    element.shadowRoot.querySelector("lightning-button").click();
    await settle();

    expect(element.shadowRoot.querySelector("lightning-datatable")).toBeNull();
    expect(byId(element, "object").value).toBe("");
    expect(searchDependencies).toHaveBeenCalledTimes(2);
  });

  it("loads Criticality and Status options from the picklist metadata", async () => {
    const element = createSearch();
    getObjectInfo.emit({ defaultRecordTypeId: "012000000000000AAA" });
    getPicklistValues.emit({
      values: [
        { label: "High", value: "High" },
        { label: "Low", value: "Low" }
      ]
    });
    await settle();

    expect(byId(element, "criticality").options).toEqual([
      { label: "All", value: "" },
      { label: "High", value: "High" },
      { label: "Low", value: "Low" }
    ]);
  });
});
