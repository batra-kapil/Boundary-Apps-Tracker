import { createElement } from "lwc";
import BoundaryNetworkGraph from "c/boundaryNetworkGraph";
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

const CRITICALITIES = ["High", "Medium", "Low"];
const DIRECTIONS = ["Inbound", "Outbound", "Bidirectional"];

function buildApps(count) {
  return Array.from({ length: count }, (_, index) => ({
    applicationId: `a01000000000${String(index).padStart(3, "0")}AAA`,
    applicationName: `App ${index}`,
    criticality: CRITICALITIES[index % 3],
    direction: DIRECTIONS[index % 3],
    integrationPattern: "Real-time API"
  }));
}

// Waits one macrotask so resolved Apex promises and re-renders settle.
// eslint-disable-next-line @lwc/lwc/no-async-operation
const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

function createGraph(props = {}) {
  const element = createElement("c-boundary-network-graph", {
    is: BoundaryNetworkGraph
  });
  Object.assign(element, props);
  document.body.appendChild(element);
  return element;
}

function nodeGroups(element) {
  return element.shadowRoot.querySelectorAll("g.graph-node-group");
}

describe("c-boundary-network-graph", () => {
  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.clearAllMocks();
  });

  it("asks for an object when none is configured", async () => {
    const element = createGraph();
    getTrackedObjectApiNames.emit(["Account"]);
    await flushPromises();

    expect(element.shadowRoot.textContent).toContain(
      "Choose an object above to see its boundary application network."
    );
    expect(
      element.shadowRoot.querySelector("lightning-combobox").options
    ).toEqual([{ label: "Account", value: "Account" }]);
  });

  it("draws one node per application, most critical first", async () => {
    const element = createGraph({ objectApiName: "Account" });
    getBoundaryImpact.emit({
      hasKnownBoundaryApplications: true,
      applications: buildApps(3)
    });
    await flushPromises();

    const nodes = nodeGroups(element);
    expect(nodes).toHaveLength(3);
    expect(nodes[0].getAttribute("aria-label")).toBe(
      "App 0: High criticality, Inbound, Real-time API"
    );
    expect(nodes[2].getAttribute("aria-label")).toContain(
      "App 2: Low criticality"
    );
    expect(
      element.shadowRoot.querySelector(".graph-center-label").textContent
    ).toBe("Account");
  });

  it("caps the diagram at 12 nodes plus an overflow node that lists the rest", async () => {
    const element = createGraph({
      objectApiName: "Account",
      fieldApiName: "Name"
    });
    getBoundaryImpact.emit({
      hasKnownBoundaryApplications: true,
      applications: buildApps(15)
    });
    await flushPromises();

    const nodes = nodeGroups(element);
    expect(nodes).toHaveLength(13);
    expect(element.shadowRoot.textContent).toContain(
      "Showing the 12 most critical of 15 connected applications."
    );
    expect(
      element.shadowRoot.querySelector(".graph-center-label").textContent
    ).toBe("Account.Name");

    nodes[12].dispatchEvent(new CustomEvent("click"));
    await flushPromises();
    const overflowItems = element.shadowRoot.querySelectorAll(
      "li.overflow-list-item"
    );
    expect(overflowItems).toHaveLength(3);

    overflowItems[0].click();
    expect(mockNavigate).toHaveBeenCalledTimes(1);
    expect(mockNavigate.mock.calls[0][0].type).toBe("standard__recordPage");
  });

  it("opens the Boundary Application when a node is clicked or activated with Enter", async () => {
    const element = createGraph({ objectApiName: "Account" });
    getBoundaryImpact.emit({
      hasKnownBoundaryApplications: true,
      applications: buildApps(1)
    });
    await flushPromises();

    const node = nodeGroups(element)[0];
    node.dispatchEvent(new CustomEvent("click"));
    node.dispatchEvent(new KeyboardEvent("keyup", { key: "Enter" }));
    node.dispatchEvent(new KeyboardEvent("keyup", { key: "a" }));

    expect(mockNavigate).toHaveBeenCalledTimes(2);
    expect(mockNavigate).toHaveBeenCalledWith({
      type: "standard__recordPage",
      attributes: {
        recordId: "a01000000000000AAA",
        objectApiName: "Boundary_Application__c",
        actionName: "view"
      }
    });
  });

  it("hides nodes excluded by the direction filter and restores them on clear", async () => {
    const element = createGraph({ objectApiName: "Account" });
    getBoundaryImpact.emit({
      hasKnownBoundaryApplications: true,
      applications: buildApps(3)
    });
    await flushPromises();

    const groups = element.shadowRoot.querySelectorAll(
      "lightning-checkbox-group"
    );
    groups[1].dispatchEvent(
      new CustomEvent("change", { detail: { value: ["Outbound"] } })
    );
    await flushPromises();
    expect(nodeGroups(element)).toHaveLength(1);

    groups[0].dispatchEvent(
      new CustomEvent("change", { detail: { value: ["High"] } })
    );
    await flushPromises();
    expect(element.shadowRoot.textContent).toContain(
      "No connected applications match the selected filters."
    );

    element.shadowRoot.querySelector("lightning-button").click();
    await flushPromises();
    expect(nodeGroups(element)).toHaveLength(3);
  });

  it("shows the empty state for an untracked object", async () => {
    const element = createGraph({ objectApiName: "Case" });
    getBoundaryImpact.emit({
      hasKnownBoundaryApplications: false,
      applications: []
    });
    await flushPromises();

    expect(element.shadowRoot.textContent).toContain(
      "No known Boundary Applications are tracked against Case yet."
    );
    expect(nodeGroups(element)).toHaveLength(0);
  });

  it("shows an error message when the Apex call fails", async () => {
    const element = createGraph({ objectApiName: "Account" });
    getBoundaryImpact.error();
    await flushPromises();

    expect(element.shadowRoot.textContent).toContain(
      "Unable to load Boundary Application data right now."
    );
  });

  it("uses the record's object on a record page", async () => {
    const element = createGraph({ recordId: "003000000000001AAA" });
    getRecordUi.emit({
      records: { "003000000000001AAA": { apiName: "Contact" } }
    });
    await flushPromises();

    expect(element.shadowRoot.querySelector("lightning-combobox")).toBeNull();
    expect(getBoundaryImpact.getLastConfig()).toEqual({
      objectApiName: "Contact",
      fieldApiName: null
    });
  });
});
