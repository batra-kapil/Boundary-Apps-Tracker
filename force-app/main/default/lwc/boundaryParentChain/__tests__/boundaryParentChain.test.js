import { createElement } from "lwc";
import BoundaryParentChain from "c/boundaryParentChain";
import { getRecord } from "lightning/uiRecordApi";

// The stubbed getFieldValue reads record.fields by the dotted path after the object name,
// so the mock record mirrors the UI API shape for spanning relationships.
function field(value, displayValue = null) {
  return { value, displayValue };
}

function relationship(fields) {
  return { value: { fields }, displayValue: null };
}

const APPLICATION = {
  Id: field("a01000000000001AAA"),
  Name: field("NetSuite ERP"),
  Criticality__c: field("High", "High"),
  Status__c: field("Active", "Active"),
  Application_Type__c: field("ERP", "ERP"),
  Technical_Owner__r: relationship({ Name: field("Ada Admin") }),
  Business_Owner__r: field(null)
};

const OBJECT_MAPPING_RECORD = {
  apiName: "Object_Mapping__c",
  fields: {
    Boundary_Application__c: field("a01000000000001AAA"),
    Boundary_Application__r: relationship(APPLICATION)
  }
};

const FIELD_MAPPING_RECORD = {
  apiName: "Field_Mapping__c",
  fields: {
    Object_Mapping__c: field("a02000000000001AAA"),
    Object_Mapping__r: relationship({
      Id: field("a02000000000001AAA"),
      Name: field("OM-0001"),
      Object_API_Name__c: field("Account"),
      Operation__c: field("Read;Upsert"),
      Sync_Frequency__c: field(null),
      Boundary_Application__c: field("a01000000000001AAA"),
      Boundary_Application__r: relationship(APPLICATION)
    })
  }
};

// Waits one macrotask so wire emits and re-renders settle.
// eslint-disable-next-line @lwc/lwc/no-async-operation
const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

function createChain(objectApiName, recordId = "a02000000000001AAA") {
  const element = createElement("c-boundary-parent-chain", {
    is: BoundaryParentChain
  });
  element.objectApiName = objectApiName;
  element.recordId = recordId;
  document.body.appendChild(element);
  return element;
}

function section(element, id) {
  return element.shadowRoot.querySelector(`section[data-id="${id}"]`);
}

describe("c-boundary-parent-chain", () => {
  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.clearAllMocks();
  });

  it("asks LDS for the parent application fields on an Object Mapping", async () => {
    createChain("Object_Mapping__c");
    await flushPromises();

    const config = getRecord.getLastConfig();
    expect(config.recordId).toBe("a02000000000001AAA");
    expect(config.optionalFields.map((f) => f.fieldApiName)).toEqual([
      "Boundary_Application__c",
      "Boundary_Application__r.Name",
      "Boundary_Application__r.Criticality__c",
      "Boundary_Application__r.Status__c",
      "Boundary_Application__r.Application_Type__c",
      "Boundary_Application__r.Technical_Owner__r.Name",
      "Boundary_Application__r.Business_Owner__r.Name"
    ]);
  });

  it("shows the parent Boundary Application with criticality, status and owners", async () => {
    const element = createChain("Object_Mapping__c");
    getRecord.emit(OBJECT_MAPPING_RECORD);
    await flushPromises();

    const application = section(element, "application");
    expect(application.querySelector("a").textContent).toBe("NetSuite ERP");
    expect(application.querySelector("a").getAttribute("href")).toBe(
      "/lightning/r/Boundary_Application__c/a01000000000001AAA/view"
    );
    expect(application.querySelector(".slds-badge").className).toContain(
      "slds-theme_error"
    );
    expect(application.textContent).toContain("Active");
    expect(application.textContent).toContain("Ada Admin");
    expect(application.textContent).toContain("Not set");
    expect(section(element, "object-mapping")).toBeNull();
  });

  it("shows the Object Mapping and the Boundary Application on a Field Mapping", async () => {
    const element = createChain("Field_Mapping__c", "a03000000000001AAA");
    await flushPromises();
    expect(getRecord.getLastConfig().optionalFields).toHaveLength(12);
    getRecord.emit(FIELD_MAPPING_RECORD);
    await flushPromises();

    const objectMapping = section(element, "object-mapping");
    expect(objectMapping.querySelector("a").textContent).toBe("OM-0001");
    expect(objectMapping.textContent).toContain("Account");
    expect(objectMapping.textContent).toContain("Read, Upsert");
    expect(objectMapping.textContent).toContain("Not documented");
    expect(section(element, "application").querySelector("a").textContent).toBe(
      "NetSuite ERP"
    );
  });

  it("explains when the user cannot read the parent", async () => {
    const element = createChain("Object_Mapping__c");
    getRecord.emit({ apiName: "Object_Mapping__c", fields: {} });
    await flushPromises();

    expect(element.shadowRoot.textContent).toContain(
      "You do not have access to the parent records."
    );
  });

  it("shows the LDS error message", async () => {
    const element = createChain("Object_Mapping__c");
    getRecord.error({ message: "The requested resource does not exist" });
    await flushPromises();

    expect(element.shadowRoot.querySelector('[role="alert"]')).not.toBeNull();
  });

  it("renders nothing to load on an unsupported object", async () => {
    const element = createChain("Account");
    await flushPromises();

    expect(getRecord.getLastConfig().optionalFields).toBeUndefined();
    expect(element.shadowRoot.querySelector("lightning-spinner")).toBeNull();
  });
});
