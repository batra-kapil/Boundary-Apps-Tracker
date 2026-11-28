import { createElement } from "lwc";
import BoundaryImpactPanel from "c/boundaryImpactPanel";
import getBoundaryImpact from "@salesforce/apex/BoundaryImpactController.getBoundaryImpact";
import getTrackedObjectApiNames from "@salesforce/apex/BoundaryImpactController.getTrackedObjectApiNames";
import { getRecordUi } from "lightning/uiRecordApi";

const mockNavigate = jest.fn();

jest.mock(
  "@salesforce/apex/BoundaryImpactController.getBoundaryImpact",
  () => {
    const { createApexTestWireAdapter } = require("@salesforce/sfdx-lwc-jest");
    return { default: createApexTestWireAdapter(jest.fn()) };
  },
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/BoundaryImpactController.getTrackedObjectApiNames",
  () => {
    const { createApexTestWireAdapter } = require("@salesforce/sfdx-lwc-jest");
    return { default: createApexTestWireAdapter(jest.fn()) };
  },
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

const IMPACT = {
  objectApiName: "Account",
  fieldApiName: "Industry",
  hasKnownBoundaryApplications: true,
  applications: [
    {
      applicationId: "a01000000000001AAA",
      applicationName: "NetSuite ERP",
      criticality: "High",
      direction: "Bidirectional",
      integrationPattern: "Real-time API",
      syncFrequency: "Hourly",
      technicalOwnerName: "Ada Admin",
      businessOwnerName: null,
      lastValidatedDate: "2026-11-01",
      isCriticalField: true,
      documentationLink: "https://example.com/netsuite"
    },
    {
      applicationId: "a01000000000002AAA",
      applicationName: "Snowflake",
      criticality: "Low",
      direction: "Outbound",
      integrationPattern: "Batch/Scheduled",
      isCriticalField: false
    }
  ]
};

// Waits one macrotask so resolved Apex promises and re-renders settle.
// eslint-disable-next-line @lwc/lwc/no-async-operation
const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

function createPanel(props = {}) {
  const element = createElement("c-boundary-impact-panel", {
    is: BoundaryImpactPanel
  });
  Object.assign(element, props);
  document.body.appendChild(element);
  return element;
}

describe("c-boundary-impact-panel", () => {
  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.clearAllMocks();
  });

  it("asks for an object when none is set on an app page", async () => {
    const element = createPanel();
    getTrackedObjectApiNames.emit(["Account", "Contact"]);
    await flushPromises();

    const combobox = element.shadowRoot.querySelector("lightning-combobox");
    expect(combobox.options).toEqual([
      { label: "Account", value: "Account" },
      { label: "Contact", value: "Contact" }
    ]);
    expect(element.shadowRoot.textContent).toContain("Choose an object above");
  });

  it("loads impact for the object chosen in the picker", async () => {
    const element = createPanel();
    const combobox = element.shadowRoot.querySelector("lightning-combobox");
    combobox.dispatchEvent(
      new CustomEvent("change", { detail: { value: "Contact" } })
    );
    await flushPromises();

    expect(getBoundaryImpact.getLastConfig()).toEqual({
      objectApiName: "Contact",
      fieldApiName: null
    });
  });

  it("renders one chip and one section per connected application", async () => {
    const element = createPanel({
      objectApiName: "Account",
      fieldApiName: "Industry"
    });
    getBoundaryImpact.emit(IMPACT);
    await flushPromises();

    expect(getBoundaryImpact.getLastConfig()).toEqual({
      objectApiName: "Account",
      fieldApiName: "Industry"
    });
    const badges = element.shadowRoot.querySelectorAll("lightning-badge");
    expect(Array.from(badges).map((badge) => badge.label)).toEqual([
      "NetSuite ERP",
      "Snowflake"
    ]);
    const sections = element.shadowRoot.querySelectorAll(
      "lightning-accordion-section"
    );
    expect(sections[0].label).toContain("NetSuite ERP");
    expect(sections[0].label).toContain("High criticality");
    expect(element.shadowRoot.textContent).toContain(
      "breaking this field will break this integration"
    );
    expect(element.shadowRoot.textContent).toContain("Not set");
    expect(element.shadowRoot.querySelector("a").href).toBe(
      "https://example.com/netsuite"
    );
  });

  it("filters by criticality and offers a reset when nothing matches", async () => {
    const element = createPanel({ objectApiName: "Account" });
    getBoundaryImpact.emit(IMPACT);
    await flushPromises();

    const [criticalityGroup] = element.shadowRoot.querySelectorAll(
      "lightning-checkbox-group"
    );
    criticalityGroup.dispatchEvent(
      new CustomEvent("change", { detail: { value: ["Low"] } })
    );
    await flushPromises();
    expect(element.shadowRoot.querySelectorAll("lightning-badge")).toHaveLength(
      1
    );

    criticalityGroup.dispatchEvent(
      new CustomEvent("change", { detail: { value: [] } })
    );
    await flushPromises();
    expect(element.shadowRoot.textContent).toContain(
      "No connected applications match the selected filters."
    );

    element.shadowRoot.querySelector("lightning-button").click();
    await flushPromises();
    expect(element.shadowRoot.querySelectorAll("lightning-badge")).toHaveLength(
      2
    );
  });

  it("shows the empty state and navigates to a new Boundary Application", async () => {
    const element = createPanel({ objectApiName: "Case" });
    getBoundaryImpact.emit({
      objectApiName: "Case",
      hasKnownBoundaryApplications: false,
      applications: []
    });
    await flushPromises();

    expect(element.shadowRoot.textContent).toContain(
      "No known Boundary Applications are tracked against this object yet."
    );
    element.shadowRoot.querySelector("lightning-button").click();
    expect(mockNavigate).toHaveBeenCalledWith({
      type: "standard__objectPage",
      attributes: {
        objectApiName: "Boundary_Application__c",
        actionName: "new"
      }
    });
  });

  it("shows an error message when the Apex call fails", async () => {
    const element = createPanel({ objectApiName: "Account" });
    getBoundaryImpact.error({ message: "You do not have permission" });
    await flushPromises();

    expect(element.shadowRoot.textContent).toContain(
      "Unable to load Boundary Application data right now."
    );
    expect(element.shadowRoot.querySelector("lightning-spinner")).toBeNull();
  });

  it("resolves the object from the record on a record page", async () => {
    const element = createPanel({ recordId: "001000000000001AAA" });
    getRecordUi.emit({
      records: { "001000000000001AAA": { apiName: "Account" } }
    });
    await flushPromises();

    expect(element.shadowRoot.querySelector("lightning-combobox")).toBeNull();
    expect(getBoundaryImpact.getLastConfig()).toEqual({
      objectApiName: "Account",
      fieldApiName: null
    });
  });
});
