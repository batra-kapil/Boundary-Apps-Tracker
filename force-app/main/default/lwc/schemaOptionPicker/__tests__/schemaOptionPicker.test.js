import { createElement } from "lwc";
import SchemaOptionPicker from "c/schemaOptionPicker";

const OPTIONS = [
  { label: "Account", value: "Account" },
  { label: "Account Contact Role", value: "AccountContactRole" },
  { label: "Contact", value: "Contact" }
];

// Waits one macrotask so resolved Apex promises and re-renders settle.
// eslint-disable-next-line @lwc/lwc/no-async-operation
const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

function createPicker(props = {}) {
  const element = createElement("c-schema-option-picker", {
    is: SchemaOptionPicker
  });
  Object.assign(
    element,
    { label: "Salesforce Object", options: OPTIONS },
    props
  );
  document.body.appendChild(element);
  return element;
}

function input(element) {
  return element.shadowRoot.querySelector("input");
}

function optionValues(element) {
  return Array.from(element.shadowRoot.querySelectorAll('[role="option"]')).map(
    (node) => node.dataset.value
  );
}

describe("c-schema-option-picker", () => {
  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.useRealTimers();
  });

  it("renders the label with a required marker", () => {
    const element = createPicker({ required: true });

    expect(element.shadowRoot.querySelector("label").textContent).toBe(
      "Salesforce Object *"
    );
  });

  it("shows the selected option's label when a value is set", async () => {
    const element = createPicker({ value: "Contact" });
    await flushPromises();

    expect(input(element).value).toBe("Contact");
  });

  it("filters options case-insensitively as the user types", async () => {
    const element = createPicker();
    input(element).dispatchEvent(new CustomEvent("focus"));
    input(element).value = "account";
    input(element).dispatchEvent(new CustomEvent("input"));
    await flushPromises();

    expect(optionValues(element)).toEqual(["Account", "AccountContactRole"]);
  });

  it("shows a no-results message when nothing matches", async () => {
    const element = createPicker();
    input(element).value = "zzz";
    input(element).dispatchEvent(new CustomEvent("input"));
    await flushPromises();

    expect(optionValues(element)).toEqual([]);
    expect(element.shadowRoot.textContent).toContain("No matches found");
  });

  it("selects an option with the keyboard and fires change", async () => {
    const element = createPicker();
    const handler = jest.fn();
    element.addEventListener("change", handler);

    input(element).dispatchEvent(new CustomEvent("focus"));
    input(element).dispatchEvent(
      new KeyboardEvent("keydown", { key: "ArrowDown" })
    );
    input(element).dispatchEvent(
      new KeyboardEvent("keydown", { key: "ArrowDown" })
    );
    input(element).dispatchEvent(
      new KeyboardEvent("keydown", { key: "ArrowUp" })
    );
    input(element).dispatchEvent(
      new KeyboardEvent("keydown", { key: "Enter" })
    );
    await flushPromises();

    expect(handler).toHaveBeenCalledTimes(1);
    expect(handler.mock.calls[0][0].detail).toEqual({
      value: "Account",
      label: "Account"
    });
    expect(input(element).value).toBe("Account");
  });

  it("selects an option on mouse down", async () => {
    const element = createPicker();
    const handler = jest.fn();
    element.addEventListener("change", handler);
    input(element).dispatchEvent(new CustomEvent("focus"));
    await flushPromises();

    element.shadowRoot
      .querySelector('[data-value="Contact"]')
      .dispatchEvent(new CustomEvent("mousedown"));

    expect(handler.mock.calls[0][0].detail.value).toBe("Contact");
  });

  it("closes and restores the label on Escape and on blur", async () => {
    jest.useFakeTimers();
    const element = createPicker({ value: "Account" });
    input(element).dispatchEvent(new CustomEvent("focus"));
    input(element).value = "Con";
    input(element).dispatchEvent(new CustomEvent("input"));
    input(element).dispatchEvent(
      new KeyboardEvent("keydown", { key: "Escape" })
    );
    await Promise.resolve();
    expect(input(element).value).toBe("Account");

    input(element).dispatchEvent(new CustomEvent("focus"));
    input(element).dispatchEvent(new CustomEvent("blur"));
    jest.advanceTimersByTime(200);
    await Promise.resolve();
    expect(
      element.shadowRoot
        .querySelector(".slds-combobox")
        .classList.contains("slds-is-open")
    ).toBe(false);
  });

  it("treats a non-array options value as empty", () => {
    const element = createPicker({ options: null });

    expect(element.options).toEqual([]);
  });
});
