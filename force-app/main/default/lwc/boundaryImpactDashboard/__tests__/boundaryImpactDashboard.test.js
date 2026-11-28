import { createElement } from "lwc";
import BoundaryImpactDashboard from "c/boundaryImpactDashboard";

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

describe("c-boundary-impact-dashboard", () => {
  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
  });

  it("passes the default object and field to the graph and the panel", () => {
    const element = createElement("c-boundary-impact-dashboard", {
      is: BoundaryImpactDashboard
    });
    element.objectApiName = "Account";
    element.fieldApiName = "Industry";
    document.body.appendChild(element);

    const graph = element.shadowRoot.querySelector("c-boundary-network-graph");
    const panel = element.shadowRoot.querySelector("c-boundary-impact-panel");
    expect(graph.objectApiName).toBe("Account");
    expect(graph.fieldApiName).toBe("Industry");
    expect(panel.objectApiName).toBe("Account");
    expect(panel.fieldApiName).toBe("Industry");
  });
});
