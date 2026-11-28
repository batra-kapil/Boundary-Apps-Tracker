import { createElement } from "lwc";
import ObjectMappingCreator from "c/objectMappingCreator";
import { getRecord } from "lightning/uiRecordApi";
import { getObjectInfo, getPicklistValues } from "lightning/uiObjectInfoApi";
import getTrackableObjects from "@salesforce/apex/SchemaDiscoveryService.getTrackableObjects";
import getFieldsForObject from "@salesforce/apex/SchemaDiscoveryService.getFieldsForObject";
import getBoundaryApplications from "@salesforce/apex/ObjectMappingCreatorController.getBoundaryApplications";
import getObjectMappingForEdit from "@salesforce/apex/ObjectMappingCreatorController.getObjectMappingForEdit";
import createObjectMapping from "@salesforce/apex/ObjectMappingCreatorController.createObjectMapping";
import updateObjectMapping from "@salesforce/apex/ObjectMappingCreatorController.updateObjectMapping";
import createFieldMappings from "@salesforce/apex/FieldMappingCreatorController.createFieldMappings";
import deleteFieldMappings from "@salesforce/apex/FieldMappingCreatorController.deleteFieldMappings";

const mockNavigate = jest.fn();

jest.mock(
  "@salesforce/apex/SchemaDiscoveryService.getTrackableObjects",
  () => ({ default: jest.fn() }),
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/SchemaDiscoveryService.getFieldsForObject",
  () => ({ default: jest.fn() }),
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/ObjectMappingCreatorController.getBoundaryApplications",
  () => ({ default: jest.fn() }),
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/ObjectMappingCreatorController.getObjectMappingForEdit",
  () => ({ default: jest.fn() }),
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/ObjectMappingCreatorController.createObjectMapping",
  () => ({ default: jest.fn() }),
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/ObjectMappingCreatorController.updateObjectMapping",
  () => ({ default: jest.fn() }),
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/FieldMappingCreatorController.createFieldMappings",
  () => ({ default: jest.fn() }),
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/FieldMappingCreatorController.deleteFieldMappings",
  () => ({ default: jest.fn() }),
  { virtual: true }
);
jest.mock("lightning/navigation", () => {
  const Navigate = Symbol("Navigate");
  const GenerateUrl = Symbol("GenerateUrl");
  const NavigationMixin = (Base) =>
    class extends Base {
      [Navigate](pageReference) {
        mockNavigate(pageReference);
      }
      [GenerateUrl]() {
        return Promise.resolve("https://example.com");
      }
    };
  NavigationMixin.Navigate = Navigate;
  NavigationMixin.GenerateUrl = GenerateUrl;
  return { NavigationMixin };
});

const APP_ID = "a01000000000001AAA";
const MAPPING_ID = "a02000000000001AAA";
const FIELD_OPTIONS = [
  { label: "Account Name", value: "Name" },
  { label: "Industry", value: "Industry" },
  { label: "Phone", value: "Phone" }
];

// Waits one macrotask so resolved Apex promises and re-renders settle.
// eslint-disable-next-line @lwc/lwc/no-async-operation
const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

function createCreator() {
  const element = createElement("c-object-mapping-creator", {
    is: ObjectMappingCreator
  });
  const toastHandler = jest.fn();
  element.addEventListener("lightning__showtoast", toastHandler);
  document.body.appendChild(element);
  return { element, toastHandler };
}

function byLabel(element, selector, label) {
  return Array.from(element.shadowRoot.querySelectorAll(selector)).find(
    (node) => node.label === label
  );
}

function change(node, value) {
  node.dispatchEvent(new CustomEvent("change", { detail: { value } }));
}

function emitPicklists() {
  getObjectInfo.emit({ defaultRecordTypeId: "012000000000000AAA" });
  getPicklistValues.emit({
    values: [
      { label: "Read", value: "Read" },
      { label: "Upsert", value: "Upsert" }
    ]
  });
}

async function fillCreateForm(element) {
  change(
    byLabel(element, "c-schema-option-picker", "Salesforce Object"),
    "Account"
  );
  await flushPromises();
  change(byLabel(element, "lightning-dual-listbox", "Fields to Map"), [
    "Name",
    "Industry"
  ]);
  change(byLabel(element, "lightning-dual-listbox", "Operation"), [
    "Read",
    "Upsert"
  ]);
  change(byLabel(element, "lightning-combobox", "Sync Frequency"), "Hourly");
  const dateInput = byLabel(element, "lightning-input", "Last Validated Date");
  dateInput.value = "2026-11-28";
  dateInput.dispatchEvent(new CustomEvent("change"));
  await flushPromises();
}

function clickButton(element, label) {
  byLabel(element, "lightning-button", label).click();
}

describe("c-object-mapping-creator", () => {
  beforeEach(() => {
    getTrackableObjects.mockResolvedValue([
      { label: "Account", value: "Account" }
    ]);
    getFieldsForObject.mockResolvedValue(FIELD_OPTIONS);
    getBoundaryApplications.mockResolvedValue([
      { label: "NetSuite ERP", value: APP_ID }
    ]);
  });

  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.clearAllMocks();
  });

  it("reports ready once connected", () => {
    const { element } = createCreator();

    expect(element.isReady).toBe(true);
  });

  it("locks the parent application when opened from its related list", async () => {
    const { element } = createCreator();
    element.initialize({
      objectApiName: "Object_Mapping__c",
      defaultFieldValues: `Boundary_Application__c=${APP_ID}`
    });
    getRecord.emit({ fields: { Name: { value: "NetSuite ERP" } } });
    await flushPromises();

    expect(getBoundaryApplications).not.toHaveBeenCalled();
    expect(
      byLabel(element, "c-schema-option-picker", "Boundary Application")
    ).toBeUndefined();
    expect(element.shadowRoot.textContent).toContain(
      "Creating this mapping under Boundary Application:"
    );
    expect(element.shadowRoot.querySelector("strong").textContent).toBe(
      "NetSuite ERP"
    );
    expect(
      byLabel(element, "c-schema-option-picker", "Salesforce Object").options
    ).toEqual([{ label: "Account", value: "Account" }]);
  });

  it("offers an application picker when opened from the tab", async () => {
    const { element } = createCreator();
    element.initialize({});
    await flushPromises();

    expect(
      byLabel(element, "c-schema-option-picker", "Boundary Application").options
    ).toEqual([{ label: "NetSuite ERP", value: APP_ID }]);
  });

  it("ignores a second initialize call", async () => {
    const { element } = createCreator();
    element.initialize({});
    element.initialize({ recordId: MAPPING_ID });
    await flushPromises();

    expect(getObjectMappingForEdit).not.toHaveBeenCalled();
  });

  it("explains a load timeout only when initialize never ran", async () => {
    const { element } = createCreator();
    element.showInitializationTimeoutError();
    await flushPromises();

    expect(element.shadowRoot.textContent).toContain(
      "This form couldn't load in time."
    );
  });

  it("shows a load error when the object list fails", async () => {
    getTrackableObjects.mockRejectedValue({
      body: { message: "Describe failed" }
    });
    const { element } = createCreator();
    element.initialize({});
    await flushPromises();

    expect(element.shadowRoot.textContent).toContain("Describe failed");
  });

  it("validates required choices before saving", async () => {
    const { element, toastHandler } = createCreator();
    element.initialize({});
    await flushPromises();

    clickButton(element, "Save");
    expect(toastHandler.mock.calls[0][0].detail.message).toBe(
      "Choose a Boundary Application before saving."
    );

    change(
      byLabel(element, "c-schema-option-picker", "Boundary Application"),
      APP_ID
    );
    clickButton(element, "Save");
    expect(toastHandler.mock.calls[1][0].detail.message).toBe(
      "Choose a Salesforce object before saving."
    );
    expect(createObjectMapping).not.toHaveBeenCalled();
  });

  it("creates the mapping and one unchecked Field Mapping per selected field", async () => {
    createObjectMapping.mockResolvedValue(MAPPING_ID);
    createFieldMappings.mockResolvedValue(["fm1", "fm2"]);
    const { element, toastHandler } = createCreator();
    element.initialize({
      defaultFieldValues: `Boundary_Application__c=${APP_ID}`
    });
    emitPicklists();
    await flushPromises();
    await fillCreateForm(element);

    clickButton(element, "Save");
    await flushPromises();

    expect(createObjectMapping).toHaveBeenCalledWith({
      objectMapping: {
        Boundary_Application__c: APP_ID,
        Object_API_Name__c: "Account",
        Operation__c: "Read;Upsert",
        Sync_Frequency__c: "Hourly",
        Last_Validated_Date__c: "2026-11-28"
      }
    });
    expect(createFieldMappings).toHaveBeenCalledWith({
      fieldMappings: [
        {
          Object_Mapping__c: MAPPING_ID,
          Field_API_Name__c: "Name",
          Is_Critical__c: false
        },
        {
          Object_Mapping__c: MAPPING_ID,
          Field_API_Name__c: "Industry",
          Is_Critical__c: false
        }
      ]
    });
    expect(toastHandler.mock.calls[0][0].detail.variant).toBe("success");
    expect(mockNavigate).toHaveBeenCalledWith({
      type: "standard__recordPage",
      attributes: {
        recordId: MAPPING_ID,
        objectApiName: "Object_Mapping__c",
        actionName: "view"
      }
    });
  });

  it("shows the duplicate message when the server rejects the mapping", async () => {
    createObjectMapping.mockRejectedValue({
      body: {
        message:
          "An Object Mapping for this Boundary Application, object, and operation already exists (OM-0001)."
      }
    });
    const { element, toastHandler } = createCreator();
    element.initialize({
      defaultFieldValues: `Boundary_Application__c=${APP_ID}`
    });
    await flushPromises();
    await fillCreateForm(element);

    clickButton(element, "Save");
    await flushPromises();

    const toast = toastHandler.mock.calls[0][0].detail;
    expect(toast.variant).toBe("error");
    expect(toast.message).toContain("already exists (OM-0001)");
    expect(createFieldMappings).not.toHaveBeenCalled();
    expect(mockNavigate).not.toHaveBeenCalled();
  });

  it("warns but still opens the record when only the field mappings fail", async () => {
    createObjectMapping.mockResolvedValue(MAPPING_ID);
    createFieldMappings.mockRejectedValue({
      body: { message: "These fields were selected more than once: Name." }
    });
    const { element, toastHandler } = createCreator();
    element.initialize({
      defaultFieldValues: `Boundary_Application__c=${APP_ID}`
    });
    await flushPromises();
    await fillCreateForm(element);

    clickButton(element, "Save");
    await flushPromises();

    expect(toastHandler.mock.calls[0][0].detail.variant).toBe("warning");
    expect(mockNavigate.mock.calls[0][0].attributes.recordId).toBe(MAPPING_ID);
  });

  it("loads an existing mapping in edit mode and saves only the field changes", async () => {
    getObjectMappingForEdit.mockResolvedValue({
      boundaryApplicationId: APP_ID,
      objectApiName: "Account",
      operation: "Read",
      syncFrequency: "Daily",
      lastValidatedDate: "2026-01-15",
      fieldMappingIdByFieldApiName: { Name: "fmName", Industry: "fmIndustry" }
    });
    updateObjectMapping.mockResolvedValue();
    createFieldMappings.mockResolvedValue(["fmPhone"]);
    deleteFieldMappings.mockResolvedValue();
    const { element, toastHandler } = createCreator();
    element.initialize({ recordId: MAPPING_ID });
    await flushPromises();

    expect(
      byLabel(element, "c-schema-option-picker", "Salesforce Object")
    ).toBeUndefined();
    expect(element.shadowRoot.textContent).toContain(
      "Salesforce Object: Account"
    );
    expect(
      byLabel(element, "lightning-dual-listbox", "Fields to Map").value
    ).toEqual(["Name", "Industry"]);

    change(byLabel(element, "lightning-dual-listbox", "Fields to Map"), [
      "Name",
      "Phone"
    ]);
    clickButton(element, "Save");
    await flushPromises();

    expect(updateObjectMapping).toHaveBeenCalledWith({
      objectMapping: {
        Id: MAPPING_ID,
        Object_API_Name__c: "Account",
        Operation__c: "Read",
        Sync_Frequency__c: "Daily",
        Last_Validated_Date__c: "2026-01-15"
      }
    });
    expect(createFieldMappings).toHaveBeenCalledWith({
      fieldMappings: [
        {
          Object_Mapping__c: MAPPING_ID,
          Field_API_Name__c: "Phone",
          Is_Critical__c: false
        }
      ]
    });
    expect(deleteFieldMappings).toHaveBeenCalledWith({
      fieldMappingIds: ["fmIndustry"]
    });
    expect(toastHandler.mock.calls[0][0].detail.message).toBe(
      "Object Mapping updated."
    );
  });

  it("shows an error toast when the edit save is rejected", async () => {
    getObjectMappingForEdit.mockResolvedValue({
      boundaryApplicationId: APP_ID,
      objectApiName: "Account",
      operation: "Read",
      syncFrequency: "Daily",
      lastValidatedDate: "2026-01-15",
      fieldMappingIdByFieldApiName: { Name: "fmName" }
    });
    updateObjectMapping.mockRejectedValue({
      body: {
        message:
          "An Object Mapping for this Boundary Application, object, and operation already exists (OM-0002)."
      }
    });
    const { element, toastHandler } = createCreator();
    element.initialize({ recordId: MAPPING_ID });
    await flushPromises();

    clickButton(element, "Save");
    await flushPromises();

    expect(toastHandler.mock.calls[0][0].detail.variant).toBe("error");
    expect(mockNavigate).not.toHaveBeenCalled();
  });

  it("returns to the parent application on cancel in create mode", async () => {
    const { element } = createCreator();
    element.initialize({
      defaultFieldValues: `Boundary_Application__c=${APP_ID}`
    });
    await flushPromises();

    clickButton(element, "Cancel");

    expect(mockNavigate).toHaveBeenCalledWith({
      type: "standard__recordPage",
      attributes: {
        recordId: APP_ID,
        objectApiName: "Boundary_Application__c",
        actionName: "view"
      }
    });
  });

  it("returns to the Object Mapping list on cancel without a parent", async () => {
    const { element } = createCreator();
    element.initialize({});
    await flushPromises();

    clickButton(element, "Cancel");

    expect(mockNavigate).toHaveBeenCalledWith({
      type: "standard__objectPage",
      attributes: { objectApiName: "Object_Mapping__c", actionName: "list" }
    });
  });
});
