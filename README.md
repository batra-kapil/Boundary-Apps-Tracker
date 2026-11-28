# Boundary Application Tracker

Know which external systems depend on a Salesforce object or field before you change it.

> **Using the app?** Start with the [user guide](docs/USER_GUIDE.md). This README covers installation, setup, metadata and testing.

![Unlocked package](https://img.shields.io/badge/Salesforce-Unlocked%20Package-00A1E0?logo=salesforce&logoColor=white)
![API version 66.0](https://img.shields.io/badge/API%20version-66.0-blue)
![Lightning Web Components](https://img.shields.io/badge/UI-LWC%20%2B%20Aura-0070D2)
![MCP](https://img.shields.io/badge/Claude-Salesforce%20Hosted%20MCP-D97757)

## Contents

- [The problem it solves](#the-problem-it-solves)
- [What it does](#what-it-does)
- [Screenshots](#screenshots)
- [Data model](#data-model)
- [How data entry works](#how-data-entry-works)
- [Impact checking](#impact-checking)
- [Following the dependency chain on record pages](#following-the-dependency-chain-on-record-pages)
- [Boundary Search](#boundary-search)
- [Dependencies by Object and Field report](#dependencies-by-object-and-field-report)
- [Asking Claude via the Salesforce Hosted MCP Server](#asking-claude-via-the-salesforce-hosted-mcp-server)
- [Architecture](#architecture)
- [Metadata reference](#metadata-reference)
- [Installation](#installation)
- [Manual setup steps](#manual-setup-steps)
- [Permission sets](#permission-sets)
- [Testing](#testing)
- [Known issues](#known-issues)
- [Roadmap](#roadmap)
- [Follow along](#follow-along)
- [Contributing](#contributing)
- [License](#license)

## The problem it solves

Salesforce data rarely stays inside Salesforce. Middleware (MuleSoft, Informatica, Boomi), ERP systems, marketing automation, CPQ and billing tools, data warehouses and BI platforms, RPA bots and custom API consumers all read from or write to your objects and fields.

None of those dependencies are visible in Setup. Deleting a field, changing its type, deleting an object or merging Accounts can silently break an integration you didn't know existed. Some failures are immediate. Others go unnoticed until the next nightly batch runs.

Boundary Application Tracker gives you one place to record which external systems touch which objects and fields. Before you change anything, you can check what depends on it.

## What it does

- **Records connected applications.** Each external system is a _Boundary Application_ with its type, integration pattern, data direction, criticality, status and owners.
- **Maps applications to objects and fields.** _Object Mappings_ say which Salesforce objects an application touches and how (Create, Read, Update, Delete, Upsert), how often it syncs and when the mapping was last validated. _Field Mappings_ list the specific fields and flag the critical ones.
- **Shows the whole chain on every record.** A Boundary Application page lists its Object Mappings and every Field Mapping under them. Object Mapping and Field Mapping pages show their parents.
- **Searches by object and field name.** The Boundary Search tab finds recorded dependencies from part of an object or field API name, with Criticality, Status and Is Critical filters.
- **Reports on dependencies.** The _Dependencies by Object and Field_ report groups every recorded dependency by object, then field.
- **Checks impact on demand.** The Boundary Impact Dashboard shows a network graph and a detail panel for any tracked object. The same check is available as a Flow/Agentforce invocable action and as an Apex REST endpoint.
- **Lets you ask Claude.** Through the Salesforce Hosted MCP Server, Claude (or Agentforce, or a Flow) can answer questions like _"What breaks if I delete `Account.Legacy_Id__c`?"_ using the records you've entered.

> **Scope:** the tracker reports **known** impact only, based on the records your team has entered. It does not discover integrations, monitor schema changes, send alerts or block deployments. An empty result means "nothing recorded", not "nothing depends on this".

## Screenshots

> The dashboard screenshot is a real capture from a development org with sample data. The remaining screenshots are illustrative previews using sample data. Each file in [`docs/screenshots/`](docs/screenshots/) can be replaced with a real PNG of the same name.

**Boundary Impact Dashboard.** The network graph (left) puts the selected object at the center, with connected applications colored by criticality and edges styled by data direction; the most critical 12 are shown and a "+N more" node lists the rest. Criticality and direction filters narrow both views. The Boundary Applications panel (right) lists the same applications as expandable rows.

![Boundary Impact Dashboard](docs/screenshots/01-impact-dashboard.png)

**Boundary Applications list view.** The inventory of external systems connected to the org.

![Boundary Applications list view](docs/screenshots/02-boundary-applications-list.png)

**Boundary Application record.** One external system with its Object Mappings related list.

![Boundary Application record](docs/screenshots/03-boundary-application-record.png)

**New Object Mapping.** Searchable object picker, Operation, Sync Frequency and bulk field selection on a single screen.

![New Object Mapping screen](docs/screenshots/04-new-object-mapping.png)

**Object Mapping record.** One object-level mapping with its Field Mappings related list.

![Object Mapping record](docs/screenshots/05-object-mapping-record.png)

**Claude answering an impact question.** Claude calls the _Check Boundary Application Impact_ tool through the Salesforce Hosted MCP Server and summarizes the result.

![Claude answering an impact question through MCP](docs/screenshots/06-claude-impact-answer.png)

## Data model

Three custom objects in a master-detail chain. Deleting a parent deletes its children.

```mermaid
erDiagram
    Boundary_Application__c ||--o{ Object_Mapping__c : "Object_Mappings"
    Object_Mapping__c ||--o{ Field_Mapping__c : "Field_Mappings"
    Boundary_Application__c }o--o| User : "Technical / Business Owner, Integration User"
```

Object API names and field API names are stored as **plain text**, not metadata references. This keeps the package portable across orgs and lets you track objects or fields that are not installed yet.

### `Boundary_Application__c` (Boundary Application)

An external system that sends data to or reads data from Salesforce. Sharing: Read/Write.

| Field                               | Type                | Meaning                                                                                                                                                                                                       |
| ----------------------------------- | ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Name` (Application Name)           | Text                | Name of the external system.                                                                                                                                                                                  |
| `Application_Type__c`               | Picklist (required) | Middleware, ERP, Marketing Automation, CPQ/Billing, Data Warehouse/BI, Support Tool, AppExchange Package, RPA, Custom API Consumer.                                                                           |
| `Integration_Pattern__c`            | Picklist (required) | Real-time API, Batch/Scheduled, CDC/Platform Event, Outbound Message, Salesforce Connect. Real-time and CDC integrations tend to fail immediately; batch integrations may fail silently until their next run. |
| `Direction__c`                      | Picklist (required) | Inbound (writes into Salesforce), Outbound (reads out), Bidirectional.                                                                                                                                        |
| `Criticality__c`                    | Picklist (required) | High, Medium, Low. High means revenue or compliance impact.                                                                                                                                                   |
| `Status__c`                         | Picklist (required) | Active, Deprecated, Planned. Only Active integrations have current-day impact.                                                                                                                                |
| `Critical_External_Id_Dependent__c` | Checkbox            | The external system stores Salesforce record Ids. Merges invalidate the losing record's Id, so this flags the app as high-risk for merges.                                                                    |
| `Technical_Owner__c`                | Lookup (User)       | Person who maintains the integration technically.                                                                                                                                                             |
| `Business_Owner__c`                 | Lookup (User)       | Person accountable for the integration on the business side.                                                                                                                                                  |
| `Integration_User__c`               | Lookup (User)       | Salesforce user the system authenticates as, if it has one.                                                                                                                                                   |
| `Documentation_Link__c`             | URL                 | Link to external docs (MuleSoft flow, Informatica mapping, API spec, wiki).                                                                                                                                   |

### `Object_Mapping__c` (Object Mapping)

Which Salesforce object a Boundary Application touches, and how. Auto-number name `OM-{0000}`. Sharing: controlled by parent.

| Field                     | Type                                 | Meaning                                                                                                                                                                                                                  |
| ------------------------- | ------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `Boundary_Application__c` | Master-Detail (Boundary Application) | The external system this mapping belongs to.                                                                                                                                                                             |
| `Object_API_Name__c`      | Text(255) (required)                 | API name of the Salesforce object, for example `Account` or `Invoice__c`.                                                                                                                                                |
| `Operation__c`            | Multi-select picklist (required)     | Create, Read, Update, Delete, Upsert.                                                                                                                                                                                    |
| `Sync_Frequency__c`       | Picklist                             | Real-time, Real-time via Platform Event, Near real-time (micro-batch), Every 5/15/30 minutes, Hourly, Every 4/6 hours, Nightly batch, Daily, Weekly, Monthly, Quarterly, On-demand / Manual, One-time historical import. |
| `Last_Validated_Date__c`  | Date                                 | When the owner last confirmed the mapping is accurate. Mappings older than six months should be re-verified.                                                                                                             |

### `Field_Mapping__c` (Field Mapping)

A specific field that an Object Mapping depends on. Auto-number name `FM-{0000}`. Sharing: controlled by parent.

| Field                           | Type                           | Meaning                                                                               |
| ------------------------------- | ------------------------------ | ------------------------------------------------------------------------------------- |
| `Object_Mapping__c`             | Master-Detail (Object Mapping) | The object-level mapping this field belongs to.                                       |
| `Field_API_Name__c`             | Text(255) (required)           | API name of the Salesforce field, for example `Email` or `Legacy_Customer_Number__c`. |
| `Object_API_Name__c`            | Formula (Text)                 | Copied from the parent Object Mapping for list views and layouts.                     |
| `Is_Critical__c`                | Checkbox (default checked)     | Deleting this field or changing its type would break the integration.                 |
| `External_System_Field_Name__c` | Text(255)                      | What the field is called in the external system. For readers only.                    |
| `Notes__c`                      | Long Text Area                 | Transformation logic, quirks, edge cases.                                             |

## How data entry works

**Schema-driven pickers instead of typed API names.** On the New and Edit screens for Object Mapping, you choose the object from a searchable list built from the org's schema (`SchemaDiscoveryService.getTrackableObjects`). The list includes every object you can access, excluding hidden/deprecated objects and custom settings. Fields come from a describe of the chosen object. You never type an API name, so typos can't create mappings that silently match nothing.

**One New/Edit screen on Object Mapping.** The `ObjectMappingNewOverride` Aura component is the New and Edit action override for Object Mapping. It hosts the `objectMappingCreator` LWC, which handles both modes:

- **New, launched from a Boundary Application's related list:** the parent application is pre-filled and locked.
- **New, launched from the Object Mapping tab:** you pick the Boundary Application from a searchable list.
- **Edit:** the Boundary Application and object are read-only, because the master-detail parent can't be reparented and changing the object would invalidate existing field mappings. You can change Operation, Sync Frequency, Last Validated Date and the field selection.

**Bulk field selection.** A dual list box shows every accessible field on the chosen object. On save, one Field Mapping is created per selected field. In Edit mode, newly selected fields are created and deselected fields are deleted. The standard New and Edit actions on Field Mapping are left as defaults, so you can still open an individual Field Mapping to set **Is Critical**, the external field name and notes.

> Field Mappings created from this screen are saved with **Is Critical** unchecked. Open each Field Mapping that would break the integration and check **Is Critical**.

**Duplicate protection.**

- An Object Mapping is a duplicate if another record has the same Boundary Application, object **and** Operation value. Operation is part of the identity on purpose: one application can legitimately have separate Read and Upsert mappings on the same object.
- A Field Mapping is rejected if the same field is already mapped under the same Object Mapping.

All writes run in user mode (`AccessLevel.USER_MODE` / `WITH USER_MODE`), so the user's own object, field and sharing permissions apply.

## Impact checking

There are three entry points. All of them call the same shared query class, `BoundaryImpactQueryService.findBoundaryMappings(objectApiName, fieldApiName)`, so they always agree on what counts as "connected". A bulk version answers any number of requests with one SOQL query, which the invocable action uses so a Flow can send many requests at once. Boundary Search uses the same class.

- **Object-level check** (no field): returns every Object Mapping for the object.
- **Field-level check:** returns only Object Mappings that have a Field Mapping for that field, one row per matching Field Mapping, including the **Is Critical** flag.

| Entry point                                            | Class                            | Used by                                                                                                         | Returns                                                                                                                                                                                                                                              |
| ------------------------------------------------------ | -------------------------------- | --------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Invocable action **Check Boundary Application Impact** | `BoundaryImpactService` (global) | Flow, Agentforce, Salesforce Hosted MCP Server                                                                  | `hasKnownBoundaryApplications`, a ready-to-read `summary`, and a flat list of applications with criticality, direction, pattern, status, owners (name and email), sync frequency, last-validated date, External Id dependency and Is Critical Field. |
| Apex REST resource                                     | `BoundaryImpactMcpResource`      | Any authenticated HTTP client: `GET /services/apexrest/boundaryImpact?objectApiName=Account&fieldApiName=Email` | Flat, conversational JSON: `hasKnownImpact`, `connectedApplications`, `summary`. Validates the object and field against the schema and returns a 400 with a readable message for unknown names.                                                      |
| LWC controller                                         | `BoundaryImpactController`       | `boundaryImpactPanel`, `boundaryNetworkGraph`, `boundaryImpactDashboard`                                        | `hasKnownBoundaryApplications` and application details for display. Also lists the distinct tracked objects for the object picker.                                                                                                                   |

### The three results

| Result                                | Meaning                                                                                                                                                                                                                 |
| ------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Impact found**                      | One or more applications are recorded against the object (or the field). The REST resource leads its summary with high-criticality applications.                                                                        |
| **Object tracked, field not tracked** | The object has Object Mappings, but none of them record a dependency on this field. That might mean the field is safe to change, or that nobody has recorded field-level detail yet. Check with the application owners. |
| **Object not tracked**                | No Object Mappings exist for the object at all, so there is no field-level data either.                                                                                                                                 |

The REST resource reports all three results with a distinct summary for each. The invocable action and the LWC controller report "found" versus "nothing recorded for this request" (`hasKnownBoundaryApplications = false`). They do not separately tell you whether the object itself is tracked. To check that with them, run an object-level check.

## Following the dependency chain on record pages

Each object has its own Lightning record page, set as the org default for desktop through the object metadata (a `View` action override of type `Flexipage`), so no App Builder activation is needed.

| Record page                                                   | What it shows                                                                                                                                                                                                                                                                                                                                                                    |
| ------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Boundary Application** (`Boundary_Application_Record_Page`) | Highlights panel with criticality, status, type and owners. The **Related** tab opens first and shows the **Object Mappings** related list (object, operations, sync frequency, last validated) and **All Field Mappings**: every Field Mapping across all of the application's Object Mappings, critical fields first, with links to each Field Mapping and its Object Mapping. |
| **Object Mapping** (`Object_Mapping_Record_Page`)             | Highlights panel with the parent Boundary Application, object, operations and sync frequency. The **Dependency Chain** card shows the parent application's criticality, status and owners. The **Related** tab opens first with the **Field Mappings** related list (field API name, Is Critical, external field name).                                                          |
| **Field Mapping** (`Field_Mapping_Record_Page`)               | The **Dependency Chain** card shows the parent Object Mapping and the Boundary Application above it. The **Related** tab lists the other Field Mappings on the same Object Mapping.                                                                                                                                                                                              |

**Why a component and not a lookup field for the grandchild list.** A standard related list can only show direct children, and Field Mapping is a grandchild of Boundary Application. The `boundaryRelatedFieldMappings` component reads the grandchildren with one user-mode query (`BoundaryRelatedDataController`), so no duplicate lookup field has to be kept in sync and the data model stays as it is. The same component shows children on an Object Mapping and siblings on a Field Mapping. It returns up to 1,000 rows and says so when there are more.

**Why a component and not formula fields for the parents.** The `boundaryParentChain` component reads the parent Object Mapping and Boundary Application through Lightning Data Service (`getRecord` with spanning fields), so field-level security and sharing apply automatically, it needs no Apex and no new fields, and one component serves both child objects. Formula fields would copy the same parent values onto every child record and need field permissions in both permission sets.

Compact layouts (`Boundary_Application_Compact`, `Object_Mapping_Compact`, `Field_Mapping_Compact`) are assigned to each object, so hover cards on the Boundary Application and Object Mapping lookups show the parent's key fields.

## Boundary Search

The **Boundary Search** tab (an App Page in the Boundary Application Tracker app) answers "what depends on this object or field?" in one place.

- Type part of an **Object name** and or a **Field name**. Matching is partial and ignores case. It runs against the object and field API names stored on the mappings. The data model stores API names only, not labels, so a search for "Account Name" will not find `Name`.
- Optional filters: **Criticality**, **Status** and **Is Critical only**.
- Results show Boundary Application (link), Object, Field, Is Critical, Operations, Criticality and Status. Every column sorts. Searching starts 300 ms after you stop typing.
- An Object Mapping with no Field Mappings appears as an _object level_ row when no field filter is set, so searching an object lists every application that touches it.
- When nothing matches, the page says **No recorded dependency**. The tracker reports known impact only, so this does not prove nothing depends on the object or field.
- At most **500 rows** return. The page says when the limit is reached.

The search goes through `BoundaryImpactQueryService.searchDependencies`, the same shared class the other entry points use. `%`, `_` and `\` in your input are escaped and match literally, input is passed only as bind variables, and the query runs in user mode.

## Dependencies by Object and Field report

The report lives in the public **Boundary Tracker Reports** folder (shared read-only with all internal users) and uses the custom report type **Boundary Apps with Object and Field Maps** (`Boundary_Apps_with_Object_and_Field_Mappings`).

- **Report type joins:** each Boundary Application **must have** at least one Object Mapping (an application with no mappings records no dependency), and each Object Mapping **may or may not have** Field Mappings, so object-level dependencies still appear.
- **Report:** summary format, grouped by Object API Name and then Field API Name, time frame _All Time_. It has two filters you can change when you run it: **Object API Name contains** and **Field API Name contains**. Both are blank by default, which shows everything.
- **Reading a field filter:** because Field Mappings are optional in the report type, setting the field filter keeps a row with a blank field for each Object Mapping on that object that does not record the field. Those rows are the "object tracked, field not tracked" case described in [The three results](#the-three-results).

## Asking Claude via the Salesforce Hosted MCP Server

Salesforce Hosted MCP Servers (beta) let you expose selected Salesforce capabilities as MCP tools to external AI clients. This project exposes the **Check Boundary Application Impact** invocable action as a tool. Claude can then answer impact questions against your live tracker data.

**How a request flows**

1. You ask Claude something like _"Use the Check Boundary Application Impact tool: what breaks if I delete the Email field on Contact?"_
2. Claude calls the tool on your org's MCP server with `objectApiName = Contact` and `fieldApiName = Email`.
3. Salesforce runs `BoundaryImpactService` **as you**, the authenticated user, so your field-level security and sharing apply. There is no shared integration user.
4. Claude summarizes the returned applications, criticality, owners and the Is Critical flag.

**Things that matter**

- **The Apex action must be `global`.** `BoundaryImpactService`, along with its `Request`, `Response` and `BoundaryApplicationImpact` inner classes, is declared `global` so the Hosted MCP Server can expose the invocable method as a tool. If you fork the class, keep it `global`.
- **Use an External Client App, not a Connected App.** The OAuth client for the MCP server is an External Client App (included in this source as `Boundary_Application_Tracker_MCP_Client`).
- **The tool description is limited to 250 characters.** The invocable method's own description is longer than that, so enter a shorter one when you add the tool to the MCP server (see [Manual setup steps](#manual-setup-steps)).
- **Name the tool in your prompt.** Claude picks tools far more reliably when you say _"use the Check Boundary Application Impact tool"_ than when you only describe the question.

## Architecture

All metadata lives in `force-app/main/default`.

### Apex classes

| Class                                 | Purpose                                                                                                                                                                                                          |
| ------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `BoundaryImpactQueryService`          | Shared query logic: finds the Object and Field Mappings connecting applications to an object or field (one query for any number of requests), and the partial-match search behind Boundary Search, in user mode. |
| `BoundaryImpactService`               | `global` invocable action **Check Boundary Application Impact** for Flow, Agentforce and the Hosted MCP Server.                                                                                                  |
| `BoundaryImpactMcpResource`           | `global` Apex REST resource at `/boundaryImpact/*` that returns flat, conversational JSON with three distinct results.                                                                                           |
| `BoundaryImpactController`            | `@AuraEnabled` controller for the impact panel, network graph and dashboard. Also lists tracked objects for the picker.                                                                                          |
| `SchemaDiscoveryService`              | Read-only, cacheable schema lookups that power the object and field pickers.                                                                                                                                     |
| `ObjectMappingCreatorController`      | Create, update and load-for-edit for Object Mappings, plus the Boundary Application picker and duplicate check.                                                                                                  |
| `FieldMappingCreatorController`       | Bulk create (with duplicate check) and bulk delete of Field Mappings.                                                                                                                                            |
| `BoundaryRelatedDataController`       | Read-only Field Mappings related to a record: grandchildren of a Boundary Application, children of an Object Mapping, siblings of a Field Mapping. User mode, critical first.                                    |
| `BoundarySearchController`            | `@AuraEnabled` controller for the Boundary Search page. Calls `BoundaryImpactQueryService.searchDependencies`.                                                                                                   |
| `TestDataFactory` and `*Test` classes | Test data and tests for every class. See [Testing](#testing).                                                                                                                                                    |

### Lightning Web Components

| Component                      | Exposed                                            | Purpose                                                                                                                                                                                                                                                                                        |
| ------------------------------ | -------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `boundaryImpactDashboard`      | App, Record, Home pages                            | Lays out the network graph (3/4 width) and impact panel (1/4 width) side by side. Stacks them on narrow screens.                                                                                                                                                                               |
| `boundaryNetworkGraph`         | App, Record, Home pages, Flow screens              | SVG diagram with the object at the center and connected applications around it. Nodes are colored by criticality and edges are styled by direction. Shows up to 12 nodes and puts the rest under a "+N" overflow node. Has criticality and direction filters. Click a node to open the record. |
| `boundaryImpactPanel`          | App, Record, Home pages, Flow screens, Utility bar | Criticality-colored chips and expandable details for each connected application: direction, pattern, sync frequency, owners, last validated, Is Critical. Includes filters and a "Track a new Boundary Application" button in the empty state.                                                 |
| `objectMappingCreator`         | Not exposed (hosted by the Aura override)          | The New/Edit screen for Object Mapping with schema pickers and bulk field selection.                                                                                                                                                                                                           |
| `schemaOptionPicker`           | Not exposed (child component)                      | Searchable, keyboard-navigable combobox used for the application, object and field pickers.                                                                                                                                                                                                    |
| `boundaryRelatedFieldMappings` | Record pages (all three objects)                   | Sortable datatable of related Field Mappings, critical first, with links and a refresh button.                                                                                                                                                                                                 |
| `boundaryParentChain`          | Record pages (Object Mapping, Field Mapping)       | Dependency Chain card: the parent Object Mapping and Boundary Application with criticality, status and owners, read through Lightning Data Service.                                                                                                                                            |
| `boundarySearch`               | App page                                           | The Boundary Search page.                                                                                                                                                                                                                                                                      |

### Aura

| Bundle                     | Purpose                                                                                                                                                                                                                                         |
| -------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `ObjectMappingNewOverride` | `lightning:actionOverride` wrapper used as the New and Edit override on Object Mapping. It reads the record Id and related-list default values and passes them to `objectMappingCreator`. Action overrides require an Aura top-level component. |

### Other metadata

| Type                     | Name                                                                                                               | Purpose                                                                                                                                                             |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Custom Application       | `Boundary_Application_Tracker`                                                                                     | Lightning app with the Boundary Impact Dashboard, Boundary Search, Boundary Applications, Object Mappings and Field Mappings tabs.                                  |
| FlexiPages               | `Boundary_Application_Impact_Dashboard`, `Boundary_Search`                                                         | App pages for the dashboard (default object `Account`) and the search.                                                                                              |
| FlexiPages               | `Boundary_Application_Record_Page`, `Object_Mapping_Record_Page`, `Field_Mapping_Record_Page`                      | Record pages, assigned as the desktop org default through each object's `View` action override.                                                                     |
| Tabs                     | `Boundary_Impact_Dashboard`, `Boundary_Search`, `Boundary_Application__c`, `Object_Mapping__c`, `Field_Mapping__c` | Navigation for the app.                                                                                                                                             |
| Layouts                  | Boundary Application Layout, Object Mapping Layout, Field Mapping Layout                                           | Page layouts. They supply the detail fields and the standard related lists (Object Mappings on the application, Field Mappings on the Object Mapping).              |
| Compact layouts          | `Boundary_Application_Compact`, `Object_Mapping_Compact`, `Field_Mapping_Compact`                                  | Highlights and hover cards.                                                                                                                                         |
| Report type              | `Boundary_Apps_with_Object_and_Field_Mappings`                                                                     | Boundary Applications with Object Mappings, with or without Field Mappings.                                                                                         |
| Report folder and report | `Boundary_Tracker_Reports`, `Dependencies_by_Object_and_Field`                                                     | See [the report](#dependencies-by-object-and-field-report).                                                                                                         |
| List views               | `All` (Boundary Applications), `All_Objects` (Object Mappings), `All_Fields_Mapping` (Field Mappings)              | Default list views.                                                                                                                                                 |
| Permission sets          | `Boundary_Applications_Admin`, `Boundary_Application_User`                                                         | See [Permission sets](#permission-sets).                                                                                                                            |
| External Client App      | `Boundary_Application_Tracker_MCP_Client` (plus its OAuth settings and policy files)                               | OAuth client for AI assistants connecting through the Hosted MCP Server. PKCE required, no consumer secret, self-authorized users, scopes `MCP` and `RefreshToken`. |
| MCP Server Definition    | `BoundaryApplicationTrackerMCP`                                                                                    | Label and description for the custom MCP server. The tool itself is added in Setup.                                                                                 |

Every item above is described in detail in the [Metadata reference](#metadata-reference).

## Metadata reference

What each piece of metadata in `force-app/main/default` contains. Field definitions and picklist values are in [Data model](#data-model).

### Project structure

```text
force-app/main/default/
  applications/        Boundary_Application_Tracker (Lightning app)
  aura/                ObjectMappingNewOverride (New/Edit override wrapper)
  classes/             9 Apex classes, 9 test classes, TestDataFactory
  externalClientApps/  Boundary_Application_Tracker_MCP_Client (plus extlClntApp* OAuth folders)
  flexipages/          2 App Pages, 3 Lightning record pages
  layouts/             3 page layouts
  lwc/                 8 Lightning web components, each with __tests__ Jest tests
  mcpServerDefinitions/ BoundaryApplicationTrackerMCP
  objects/             3 custom objects with fields, compact layouts and list views
  permissionsets/      Boundary_Applications_Admin, Boundary_Application_User
  reportTypes/         Boundary_Apps_with_Object_and_Field_Mappings
  reports/             Boundary_Tracker_Reports folder and its report
  tabs/                5 tabs
scripts/apex/          seed-sample-data.apex, delete-sample-data.apex
```

### Custom objects

| Object                    | Name field                                    | Sharing (internal and external) | Compact layout                 | Action overrides                                                                                                               | Reports, search, history |
| ------------------------- | --------------------------------------------- | ------------------------------- | ------------------------------ | ------------------------------------------------------------------------------------------------------------------------------ | ------------------------ |
| `Boundary_Application__c` | Application Name (Text)                       | Read/Write                      | `Boundary_Application_Compact` | View (desktop): `Boundary_Application_Record_Page`                                                                             | On, on, off              |
| `Object_Mapping__c`       | Object Mapping Name (Auto Number `OM-{0000}`) | Controlled by Parent            | `Object_Mapping_Compact`       | New and Edit (desktop and phone): Lightning component `ObjectMappingNewOverride`. View (desktop): `Object_Mapping_Record_Page` | On, on, off              |
| `Field_Mapping__c`        | Field Mapping Name (Auto Number `FM-{0000}`)  | Controlled by Parent            | `Field_Mapping_Compact`        | View (desktop): `Field_Mapping_Record_Page`                                                                                    | On, on, off              |

Relationships: `Object_Mapping__c.Boundary_Application__c` is a master-detail with child relationship `Object_Mappings__r`. `Field_Mapping__c.Object_Mapping__c` is a master-detail with child relationship `Field_Mappings__r`. Neither can be reparented. The three User lookups on Boundary Application (`Technical_Owner__c`, `Business_Owner__c`, `Integration_User__c`) use the Set Null delete constraint.

`Field_Mapping__c.Is_Critical__c` defaults to **checked** in the field metadata. The New/Edit Object Mapping screen sends `false` explicitly, so mappings created there start unchecked, while a Field Mapping created with the standard New button starts checked.

### Page layouts

| Layout                      | Information section, left column                                                           | Information section, right column                                                                            | Related list (columns, sort)                                                                                           |
| --------------------------- | ------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------- |
| Boundary Application Layout | Name, Application Type, Integration Pattern, Direction, Criticality, Status (all required) | Owner, Technical Owner, Business Owner, Integration User, Critical External Id Dependent, Documentation Link | **Object Mappings**: Name, Object API Name, Operation, Sync Frequency, Last Validated Date. Sorted by Object API Name. |
| Object Mapping Layout       | Boundary Application, Object API Name, Operation (required), Name (read-only)              | Sync Frequency, Last Validated Date                                                                          | **Field Mappings**: Name, Field API Name, Is Critical, External System Field Name. Sorted by Field API Name.           |
| Field Mapping Layout        | Name (read-only), Field API Name, Object Mapping (required)                                | Object API Name (read-only formula), Is Critical, External System Field Name, Notes                          | None. Sibling Field Mappings are shown by a component on the record page.                                              |

Each layout also has a System Information section (Created By, Last Modified By). On the Lightning record pages, the layouts supply the related lists shown by the Related List container, and the layout's field list is replaced by the page's own Field Section.

### Compact layouts

Compact layouts drive the highlights panel on mobile and the hover cards on lookups.

| Compact layout                 | Fields                                                                           |
| ------------------------------ | -------------------------------------------------------------------------------- |
| `Boundary_Application_Compact` | Name, Criticality, Status, Application Type, Technical Owner, Business Owner     |
| `Object_Mapping_Compact`       | Name, Boundary Application, Object API Name, Sync Frequency, Last Validated Date |
| `Field_Mapping_Compact`        | Name, Field API Name, Object API Name, Is Critical, Object Mapping               |

`Operation__c` is not in `Object_Mapping_Compact`: Salesforce does not allow multi-select picklists in compact layouts.

### Lightning pages

The three record pages use the `flexipage:recordHomeTemplateDesktop` template: a header, a main region with a tab set (Related and Details), and a sidebar. The header holds a Dynamic Highlights Panel with Edit and Delete actions.

| Page                                    | Type        | Highlights panel fields                                                                     | Related tab                                                                                      | Details tab (two columns)                                                                                                                                                                 | Sidebar               | Opens on                                                |
| --------------------------------------- | ----------- | ------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------- | ------------------------------------------------------- |
| `Boundary_Application_Record_Page`      | Record page | Name; Criticality, Status, Application Type, Technical Owner, Business Owner                | Related List container (Object Mappings) and `boundaryRelatedFieldMappings` (All Field Mappings) | Name, Application Type, Integration Pattern, Direction, Criticality, Status, Technical Owner, Business Owner, Integration User, Critical External Id Dependent, Documentation Link, Owner | Empty                 | Related                                                 |
| `Object_Mapping_Record_Page`            | Record page | Name; Boundary Application, Object API Name, Operation, Sync Frequency, Last Validated Date | Related List container (Field Mappings)                                                          | Name, Boundary Application, Object API Name, Operation, Sync Frequency, Last Validated Date                                                                                               | `boundaryParentChain` | Related                                                 |
| `Field_Mapping_Record_Page`             | Record page | Name; Field API Name, Object API Name, Is Critical, Object Mapping                          | `boundaryRelatedFieldMappings` (sibling Field Mappings)                                          | Name, Object Mapping, Field API Name, Object API Name, Is Critical, External System Field Name, Notes                                                                                     | `boundaryParentChain` | Details                                                 |
| `Boundary_Application_Impact_Dashboard` | App page    | Not applicable                                                                              | Not applicable                                                                                   | Not applicable                                                                                                                                                                            | Not applicable        | `boundaryImpactDashboard` with default object `Account` |
| `Boundary_Search`                       | App page    | Not applicable                                                                              | Not applicable                                                                                   | Not applicable                                                                                                                                                                            | Not applicable        | `boundarySearch`                                        |

The Activities panel the page generator adds by default was removed, because activities are turned off on all three objects. Both App Pages use the `flexipage:appHomeTemplateHeaderTwoColumnsLeftSidebar` template with their component in the first region.

### Tabs and the Lightning app

| Tab                         | Type           | Shows                                   | Icon                |
| --------------------------- | -------------- | --------------------------------------- | ------------------- |
| `Boundary_Impact_Dashboard` | Lightning page | `Boundary_Application_Impact_Dashboard` | Custom68: Globe     |
| `Boundary_Search`           | Lightning page | `Boundary_Search`                       | Custom39: Telescope |
| `Boundary_Application__c`   | Custom object  | Boundary Applications                   | Custom21: Computer  |
| `Object_Mapping__c`         | Custom object  | Object Mappings                         | Custom67: Gears     |
| `Field_Mapping__c`          | Custom object  | Field Mappings                          | Custom19: Wrench    |

The **Boundary Application Tracker** app (`Boundary_Application_Tracker`) is a Lightning app with standard navigation for desktop (form factor Large). Its tabs, in order: Boundary Impact Dashboard, Boundary Search, Boundary Applications, Object Mappings, Field Mappings.

### List views

| Object               | List view (label)                         | Shows           | Columns                                                                                                                                                                            |
| -------------------- | ----------------------------------------- | --------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Boundary Application | `All` (All Applications)                  | My records only | Name, Application Type, Criticality, Direction, Integration Pattern, Status, Technical Owner, Business Owner, Critical External Id Dependent, Integration User, Documentation Link |
| Object Mapping       | `All_Objects` (All Objects)               | All records     | Name, Object API Name, Boundary Application, Operation, Sync Frequency                                                                                                             |
| Field Mapping        | `All_Fields_Mapping` (All Fields Mapping) | All records     | Name, Object Mapping, Object API Name, Field API Name, Is Critical, External System Field Name, Notes                                                                              |

### Report type and report

**Report type** `Boundary_Apps_with_Object_and_Field_Mappings`, label _Boundary Apps with Object and Field Maps_, category Other Reports, deployed.

| Object in the chain  | Join                                             | Fields available (checked by default in bold)                                                                                                                |
| -------------------- | ------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Boundary Application | Primary object                                   | **Name**, **Criticality**, **Status**, **Application Type**, Integration Pattern, Direction, Critical External Id Dependent, Technical Owner, Business Owner |
| Object Mapping       | Each application **must have** at least one      | **Name**, **Object API Name**, **Operation**, **Sync Frequency**, Last Validated Date                                                                        |
| Field Mapping        | Each Object Mapping **may or may not have** them | **Name**, **Field API Name**, **Is Critical**, External System Field Name                                                                                    |

**Report** `Dependencies_by_Object_and_Field` (_Dependencies by Object and Field_) in the folder `Boundary_Tracker_Reports` (_Boundary Tracker Reports_).

| Setting      | Value                                                                                                      |
| ------------ | ---------------------------------------------------------------------------------------------------------- |
| Format       | Summary, with details, subtotals and grand total                                                           |
| Groupings    | 1. Object Mapping: Object API Name (ascending). 2. Field Mapping: Field API Name (ascending)               |
| Columns      | Application Name, Criticality, Status, Operation, Sync Frequency, Is Critical, Field Mapping Name          |
| Filters      | Object API Name contains (blank). Field API Name contains (blank). Both editable when you run the report.  |
| Time frame   | Last Validated Date, All Time. Without this, Salesforce defaults the report to the current fiscal quarter. |
| Scope        | All records the running user can see                                                                       |
| Folder share | View access for the All Internal Users group                                                               |

### Permission sets in detail

| Grant                                                                                                                                                                             | Boundary Applications Admin | Boundary Application User |
| --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------- | ------------------------- |
| Boundary Application object                                                                                                                                                       | Create, Read, Edit, Delete  | Read                      |
| Object Mapping object                                                                                                                                                             | Create, Read, Edit, Delete  | Read                      |
| Field Mapping object                                                                                                                                                              | Create, Read, Edit, Delete  | Read                      |
| View All, Modify All                                                                                                                                                              | No                          | No                        |
| Boundary Application: Technical Owner, Business Owner, Integration User, Critical External Id Dependent, Documentation Link                                                       | Edit                        | Read                      |
| Object Mapping: Sync Frequency, Last Validated Date                                                                                                                               | Edit                        | Read                      |
| Field Mapping: Is Critical, External System Field Name, Notes                                                                                                                     | Edit                        | Read                      |
| Field Mapping: Object API Name (formula)                                                                                                                                          | Read                        | Read                      |
| Apex: `BoundaryImpactController`, `BoundaryImpactService`, `BoundaryImpactMcpResource`, `BoundaryImpactQueryService`, `BoundaryRelatedDataController`, `BoundarySearchController` | Yes                         | Yes                       |
| Apex: `ObjectMappingCreatorController`, `FieldMappingCreatorController`, `SchemaDiscoveryService`                                                                                 | Yes                         | No                        |
| App: Boundary Application Tracker                                                                                                                                                 | Visible                     | Visible                   |
| Tabs: all five                                                                                                                                                                    | Visible                     | Visible                   |
| User permission: Run Reports                                                                                                                                                      | Yes                         | Yes                       |

Required fields (the five required picklists and Name on Boundary Application, Object API Name and Operation on Object Mapping, Field API Name on Field Mapping, and both master-detail fields) don't appear in the permission sets. Salesforce doesn't allow field-level security on required fields; access to them follows object access.

### Apex classes in detail

Every class is `with sharing` (the two `global` classes are `global with sharing`), uses API version 66.0, and queries with `WITH USER_MODE` or `AccessLevel.USER_MODE`.

| Class                            | Entry points                                                                                                                                                                                          |
| -------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `BoundaryImpactQueryService`     | `findBoundaryMappings(String objectApiName, String fieldApiName)`; bulk `findBoundaryMappings(List<ImpactRequest>)`, one query for all requests; `searchDependencies(SearchCriteria)`, 500-row limit. |
| `BoundaryImpactService`          | `@InvocableMethod` **Check Boundary Application Impact**: `checkBoundaryApplicationImpact(List<Request>)` returns `List<Response>`.                                                                   |
| `BoundaryImpactMcpResource`      | `@RestResource(urlMapping='/boundaryImpact/*')`, `@HttpGet checkImpact()`. Status codes 200, 400, 403 and 500.                                                                                        |
| `BoundaryImpactController`       | `@AuraEnabled(cacheable=true)`: `getBoundaryImpact(objectApiName, fieldApiName)`, `getTrackedObjectApiNames()`.                                                                                       |
| `BoundaryRelatedDataController`  | `@AuraEnabled(cacheable=true) getRelatedFieldMappings(Id recordId)`. Accepts a Boundary Application, Object Mapping or Field Mapping Id. 1,000-row limit.                                             |
| `BoundarySearchController`       | `@AuraEnabled(cacheable=true) searchDependencies(objectName, fieldName, criticality, status, criticalOnly)`.                                                                                          |
| `ObjectMappingCreatorController` | `getBoundaryApplications()` (cacheable), `getObjectMappingForEdit(Id)`, `createObjectMapping(Object_Mapping__c)`, `updateObjectMapping(Object_Mapping__c)`.                                           |
| `FieldMappingCreatorController`  | `createFieldMappings(List<Field_Mapping__c>)`, `deleteFieldMappings(List<Id>)`.                                                                                                                       |
| `SchemaDiscoveryService`         | `@AuraEnabled(cacheable=true)`: `getTrackableObjects()`, `getFieldsForObject(String objectApiName)`.                                                                                                  |

Every `@AuraEnabled` method returns errors as an `AuraHandledException` with a plain message.

### Lightning web components in detail

| Component                      | Targets                                            | Public properties                                                              | Data access                                                                                                                                                            |
| ------------------------------ | -------------------------------------------------- | ------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `boundaryImpactDashboard`      | App, Record, Home pages                            | `objectApiName`, `fieldApiName`                                                | None (passes them to its two children)                                                                                                                                 |
| `boundaryImpactPanel`          | App, Record, Home pages, Flow screens, Utility bar | `recordId`, `objectApiName`, `fieldApiName`                                    | Wire: `BoundaryImpactController.getBoundaryImpact`, `getTrackedObjectApiNames`; LDS `getRecordUi`                                                                      |
| `boundaryNetworkGraph`         | App, Record, Home pages, Flow screens              | `recordId`, `objectApiName`, `fieldApiName`                                    | Same as the panel                                                                                                                                                      |
| `boundaryRelatedFieldMappings` | Record pages for the three tracker objects         | `recordId`                                                                     | Wire: `BoundaryRelatedDataController.getRelatedFieldMappings`; `refreshApex` for the refresh button                                                                    |
| `boundaryParentChain`          | Record pages for Object Mapping and Field Mapping  | `recordId`, `objectApiName`                                                    | LDS `getRecord` with spanning `optionalFields`; no Apex                                                                                                                |
| `boundarySearch`               | App page                                           | None                                                                           | Imperative `BoundarySearchController.searchDependencies` (300 ms debounce); LDS `getObjectInfo` and `getPicklistValues` for the filters                                |
| `objectMappingCreator`         | Not exposed                                        | Methods `initialize()`, `showInitializationTimeoutError()`; property `isReady` | Imperative calls to `SchemaDiscoveryService`, `ObjectMappingCreatorController`, `FieldMappingCreatorController`; LDS `getRecord`, `getObjectInfo`, `getPicklistValues` |
| `schemaOptionPicker`           | Not exposed                                        | `label`, `placeholder`, `required`, `disabled`, `options`, `value`             | None; fires a `change` event                                                                                                                                           |

All templates use `lwc:if`, `lwc:elseif` and `lwc:else`.

### Tests

| Apex test class                      | Test methods | Jest test file                         | Tests  |
| ------------------------------------ | ------------ | -------------------------------------- | ------ |
| `BoundaryImpactQueryServiceTest`     | 16           | `boundaryImpactDashboard.test.js`      | 1      |
| `BoundaryImpactServiceTest`          | 5            | `boundaryImpactPanel.test.js`          | 7      |
| `BoundaryImpactMcpResourceTest`      | 11           | `boundaryNetworkGraph.test.js`         | 8      |
| `BoundaryImpactControllerTest`       | 7            | `boundaryRelatedFieldMappings.test.js` | 7      |
| `BoundaryRelatedDataControllerTest`  | 10           | `boundaryParentChain.test.js`          | 6      |
| `BoundarySearchControllerTest`       | 19           | `boundarySearch.test.js`               | 12     |
| `ObjectMappingCreatorControllerTest` | 13           | `objectMappingCreator.test.js`         | 14     |
| `FieldMappingCreatorControllerTest`  | 11           | `schemaOptionPicker.test.js`           | 8      |
| `SchemaDiscoveryServiceTest`         | 8            |                                        |        |
| **Total**                            | **100**      |                                        | **63** |

`TestDataFactory` (`@isTest`) creates the test records and test users (Minimum Access profile, with or without a tracker permission set).

## Installation

### Prerequisites

- [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli) (`sf`).
- A Developer Edition org, sandbox or scratch org with Lightning Experience. To use the Claude integration, the org needs access to the Salesforce Hosted MCP Server beta.
- Permission to deploy metadata (Modify All Data or Customize Application).

> Every Apex class has a test class. A check-only deploy of the package source with `RunLocalTests` passed in a Developer Edition org (100 test methods, every class at 90% coverage or more). See [Testing](#testing).

### Deploy from source

```bash
git clone https://github.com/batra-kapil/Boundary-Apps-Tracker.git
cd Boundary-Apps-Tracker

# Authorize your org (opens a browser)
sf org login web --alias my-org

# Deploy everything in force-app
sf project deploy start --source-dir force-app --target-org my-org
```

If your org doesn't have the Hosted MCP Server beta, or your user can't deploy External Client Apps, deploy without those components and set them up by hand later:

```bash
sf project deploy start --target-org my-org \
  --source-dir force-app/main/default/applications \
  --source-dir force-app/main/default/aura \
  --source-dir force-app/main/default/classes \
  --source-dir force-app/main/default/flexipages \
  --source-dir force-app/main/default/layouts \
  --source-dir force-app/main/default/lwc \
  --source-dir force-app/main/default/objects \
  --source-dir force-app/main/default/permissionsets \
  --source-dir force-app/main/default/reportTypes \
  --source-dir force-app/main/default/reports \
  --source-dir force-app/main/default/tabs
```

### Assign permission sets

```bash
# People who maintain the inventory
sf org assign permset --name Boundary_Applications_Admin --target-org my-org

# Read-only users (add --on-behalf-of <username> to assign to someone else)
sf org assign permset --name Boundary_Application_User --target-org my-org
```

### Sample data

`scripts/apex/seed-sample-data.apex` creates three Boundary Applications (Northwind ERP, Brightwave Marketing Automation and Summit Data Warehouse), 8 Object Mappings and 22 Field Mappings on Account, Contact, Opportunity and Case, using only standard fields. One mapping (Summit Data Warehouse on Account) has no Field Mappings, to show an object-level dependency. You become the technical and business owner.

```bash
sf apex run --file scripts/apex/seed-sample-data.apex --target-org my-org
```

The script is safe to run again: it replaces only the three sample applications, by name, and never touches other records. To remove the sample data:

```bash
sf apex run --file scripts/apex/delete-sample-data.apex --target-org my-org
```

### Package version

Package version coming soon. Deploy from source for now.

## Manual setup steps

These steps don't deploy reliably through metadata. Do them once per org. Replace every `<PLACEHOLDER>` with your own value.

### Record pages, search tab and report: no manual steps

The three record pages are assigned as the **desktop** org default by the object metadata, the Boundary Search tab is added to the app by the app metadata, and the report folder is shared by its folder metadata. To check the assignment, open **Setup > Object Manager > Boundary Application > Lightning Record Pages**: `Boundary Application Record Page` shows as the org default. The same applies to Object Mapping and Field Mapping.

The Salesforce mobile app (phone) still uses the system default page. To use the new pages on phones too, open each page in **Setup > Object Manager > _object_ > Lightning Record Pages > _page_ > Edit** (Lightning App Builder), click **Activation**, open **Org Default**, choose **Desktop and phone** and save.

### 1. Confirm the New and Edit overrides on Object Mapping

The object metadata already sets `ObjectMappingNewOverride` as the New and Edit override. After deploying, confirm it in **Setup → Object Manager → Object Mapping → Buttons, Links, and Actions**. If **New** or **Edit** still shows the standard page, edit the action, choose **Lightning component** and select `c:ObjectMappingNewOverride`.

### 2. Create and activate the custom MCP server

1. In **Setup**, search for **MCP Servers** (beta).
2. Open the **Boundary Application Tracker MCP** server if the deploy created it. Otherwise create a new custom server with that name.
3. Add a tool of type **Apex action** and select **Check Boundary Application Impact** (`BoundaryImpactService`).
4. Enter a tool description of 250 characters or fewer. For example (228 characters):

   ```text
   Checks which external systems (Boundary Applications) depend on a Salesforce object or field. Call before deleting or changing a field, deleting an object, or merging records. objectApiName is required; fieldApiName is optional.
   ```

5. Save and **activate** the server. Copy its server URL. That is `<YOUR_MCP_SERVER_URL>` below.

### 3. Create or complete the External Client App

The source includes `Boundary_Application_Tracker_MCP_Client`. If it deployed, open it in **Setup → External Client App Manager** and check the settings below. If it didn't deploy, create a new External Client App with these settings. Use an External Client App, not a Connected App.

| Setting                                  | Value                                                                                                                                  |
| ---------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| Distribution state                       | Local                                                                                                                                  |
| Contact email                            | `<YOUR_ADMIN_EMAIL>`                                                                                                                   |
| Enable OAuth                             | Yes                                                                                                                                    |
| Callback URLs                            | `https://claude.ai/api/mcp/auth_callback` (claude.ai and Claude Desktop connectors)<br>`http://localhost:38000/callback` (Claude Code) |
| OAuth scopes                             | Access Salesforce hosted MCP servers (`MCP`) and Perform requests at any time (`RefreshToken`)                                         |
| Require PKCE                             | Yes                                                                                                                                    |
| Require secret for Web Server Flow       | No (no consumer secret)                                                                                                                |
| Client credentials, device and JWT flows | Off                                                                                                                                    |
| Permitted users (policies)               | All users may self-authorize                                                                                                           |

> The deployed metadata contains only the claude.ai callback URL. Add `http://localhost:38000/callback` by hand if you'll use Claude Code.

After saving, open **Settings → OAuth Settings → Consumer Key and Secret** and copy the **Consumer Key**. That is `<YOUR_CONSUMER_KEY>`. Treat it as private and never commit it.

### 4. Connect Claude

Each user signs in with their own Salesforce credentials the first time they connect.

**claude.ai or Claude Desktop:** go to **Settings → Connectors → Add custom connector**. Enter `<YOUR_MCP_SERVER_URL>`, and under advanced settings enter `<YOUR_CONSUMER_KEY>` as the OAuth Client ID. Leave the client secret empty.

**Claude Code:**

```bash
claude mcp add --transport http \
  --client-id <YOUR_CONSUMER_KEY> \
  --callback-port 38000 \
  boundary-app-tracker <YOUR_MCP_SERVER_URL>
```

Then run `/mcp` inside Claude Code to complete the Salesforce login.

**Try it:**

```text
Use the Check Boundary Application Impact tool to tell me what breaks if I delete the Email field on Contact.
```

## Permission sets

| Permission set                                                  | Grants                                                                                                                                                                                                                                                                                    | Assign to                                                                                                                             |
| --------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| **Boundary Applications Admin** (`Boundary_Applications_Admin`) | Create, read, edit and delete on all three objects. Edit access on all custom fields (the formula field is read-only). Access to all nine Apex controller and service classes, the app, the five tabs and Run Reports. No View All or Modify All.                                         | Admins and integration owners who maintain the inventory. Required for the New/Edit Object Mapping screen.                            |
| **Boundary Application User** (`Boundary_Application_User`)     | Read-only access to all three objects and their fields. Access to `BoundaryImpactController`, `BoundaryImpactService`, `BoundaryImpactMcpResource`, `BoundaryImpactQueryService`, `BoundaryRelatedDataController` and `BoundarySearchController`, the app, the five tabs and Run Reports. | Admins, developers and release managers who check impact (in the dashboard, Flow, Agentforce or Claude) but don't edit the inventory. |

Impact checks, the record page components and Boundary Search run in user mode, so a user without read access to these objects gets an error or empty results, not someone else's data. Writes from the New/Edit Object Mapping screen also run in user mode, so a user with only **Boundary Application User** cannot create, edit or delete mappings. Apex tests prove both with `System.runAs`.

## Testing

```bash
# Apex: every test class, with per-class coverage
sf apex run test --test-level RunLocalTests --code-coverage --result-format human --wait 20 --target-org my-org

# Check-only deploy of the package source with tests (leave out the MCP server and External Client App folders)
sf project deploy validate --test-level RunLocalTests --target-org my-org \
  --source-dir force-app/main/default/applications --source-dir force-app/main/default/aura \
  --source-dir force-app/main/default/classes --source-dir force-app/main/default/flexipages \
  --source-dir force-app/main/default/layouts --source-dir force-app/main/default/lwc \
  --source-dir force-app/main/default/objects --source-dir force-app/main/default/permissionsets \
  --source-dir force-app/main/default/reportTypes --source-dir force-app/main/default/reports \
  --source-dir force-app/main/default/tabs

# LWC Jest tests (run npm install once first)
npm run test:unit
```

Apex tests build their data with `TestDataFactory`, which reads picklist values from the field describe. They cover positive, negative and bulk (251 record) cases, the three REST outcomes, the invocable action, duplicate protection, and read-only and no-access users with `System.runAs`.

## Known issues

- **Salesforce Hosted MCP Servers are in beta.** Setup screens, behavior and availability may change.
- **The claude.ai custom connector has had OAuth and tool-invocation bugs** with Salesforce Hosted MCP: failed sign-ins, or the tool not being called. Claude Code (`claude mcp add` above) has been the more reliable fallback.
- **The MCP server definition may not persist through a metadata deploy.** `BoundaryApplicationTrackerMCP` contains only a label and description, and the tool configuration isn't in source. Expect to add the tool and activate the server in Setup (step 2 above).
- **The new record pages are the desktop org default only.** Phones keep the system default page until you activate them for phone (see [Manual setup steps](#manual-setup-steps)).
- **Boundary Search matches API names, not labels,** because only API names are stored on the mappings.
- **The Boundary Applications list view `All` is labelled "All Applications" but shows only your own records** (its filter scope is Mine). Change the filter in the list view, or in `All.listView-meta.xml`, if you want every record.
- **The impact panel and network graph use the `getRecordUi` wire adapter.** Check whether it is deprecated in your release before relying on it long term.

## Roadmap

These are ideas only. **None of them is built.**

- **Bulk setup wizard** for entering many applications and mappings at once.
- **Agentforce topic wiring** so an Agentforce agent calls the impact action automatically before suggesting metadata changes.
- **JIRA integration** to attach impact results to change tickets.

## Follow along

If you find this project useful, **[subscribe to SF Bolt on YouTube](https://youtube.com/SalesforceBolt)** for content on AI, Agentforce, LWC and more, and read the blog at **[salesforcebolt.com](https://www.salesforcebolt.com/)**.

## Contributing

Issues and pull requests are welcome.

1. Fork the repo and create a branch.
2. Deploy to a scratch org or Developer Edition org and test your change there.
3. Run `npm install` once, then `npm run lint` and `npm run prettier:verify` before committing. The Husky pre-commit hook runs Prettier, ESLint and LWC Jest on staged files.
4. Don't commit org-specific values: usernames, org Ids, My Domain URLs, consumer keys or real people's data.
5. Open a pull request that explains what changed and how you tested it.

## License

Released under the [MIT License](LICENSE).
