# Boundary Application Tracker: user guide

This guide is for admins, developers and release managers who use the Boundary Application Tracker to check what depends on a Salesforce object or field. For installation, metadata details and testing, see the [README](../README.md).

The examples use the sample data that ships with the app: **Northwind ERP**, **Brightwave Marketing Automation** and **Summit Data Warehouse**. Ask your admin to load it into a sandbox if you'd like to follow along.

## Contents

1. [What the tracker tells you](#1-what-the-tracker-tells-you)
2. [Find what depends on an object or field](#2-find-what-depends-on-an-object-or-field)
3. [Check impact before you change something](#3-check-impact-before-you-change-something)
4. [Read the results](#4-read-the-results)
5. [Record a new Boundary Application](#5-record-a-new-boundary-application)
6. [Add Object Mappings and Field Mappings](#6-add-object-mappings-and-field-mappings)
7. [Keep the inventory current](#7-keep-the-inventory-current)
8. [Use the Dependencies by Object and Field report](#8-use-the-dependencies-by-object-and-field-report)
9. [What each permission set lets you do](#9-what-each-permission-set-lets-you-do)
10. [Troubleshooting](#10-troubleshooting)

## 1. What the tracker tells you

The tracker records which external systems read from or write to which Salesforce objects and fields. It's built from three kinds of record:

| Record                   | What it says                                                                                             | Example                                                   |
| ------------------------ | -------------------------------------------------------------------------------------------------------- | --------------------------------------------------------- |
| **Boundary Application** | An external system that exchanges data with Salesforce, how critical it is and who owns it.              | Northwind ERP: ERP, High criticality, Active              |
| **Object Mapping**       | One Salesforce object the application touches, how (Create, Read, Update, Delete, Upsert) and how often. | Northwind ERP reads and upserts Account in real time      |
| **Field Mapping**        | One field on that object the application depends on, and whether it is critical.                         | Northwind ERP depends on Account.AccountNumber (critical) |

**Known impact only.** The tracker shows what your team has recorded. It doesn't discover integrations, watch for schema changes or block deployments. When it says **No recorded dependency**, that means nobody has recorded one, not that nothing depends on the field. Before deleting anything important, still check with the application owners.

Open the app from the App Launcher: **Boundary Application Tracker**. Its tabs are Boundary Impact Dashboard, Boundary Search, Boundary Applications, Object Mappings and Field Mappings.

## 2. Find what depends on an object or field

### Search by name

Use the **Boundary Search** tab when you know the object or field you're about to change.

1. Open **Boundary Search**.
2. Type part of the object's API name in **Object name**, for example `Account`.
3. Optionally, type part of the field's API name in **Field name**, for example `Industry`.
4. Optionally narrow the results with **Criticality**, **Status** or **Is Critical only**.

Results appear as you type, after a short pause. Each row shows the Boundary Application (click it to open the record), the object, the field, whether the field is critical, the operations, and the application's criticality and status. Click any column heading to sort. Critical fields are listed first.

Things to know:

- **Use API names, not labels.** Search for `Industry`, `AccountNumber` or `Legacy_Id__c`, not "Account Number". Case doesn't matter, and part of a name is enough (`acc` finds Account).
- **"(object level, no fields recorded)"** in the Field column means the application uses the object but nobody has recorded which fields. Treat it as "could depend on any field".
- **`%` and `_` are matched literally.** Searching `_` finds field names that contain an underscore; it isn't a wildcard.
- **At most 500 rows.** If the page says it's showing the first 500, add a field name or a filter.
- **Clear** resets the search and all filters.

**Example.** Object `Account` and field `Industry` returns three applications. Brightwave Marketing Automation marks Industry as critical, while Northwind ERP and Marketo use it but not critically.

### Follow the chain on the records

Every record shows where it sits in the chain:

- **A Boundary Application** opens on the **Related** tab, which lists its **Object Mappings** and then **All Field Mappings**: every field across all of its objects, critical fields first. On Northwind ERP you'll see Account, Opportunity and Case, then 9 Field Mappings, 5 of them critical.
- **An Object Mapping** shows a **Dependency Chain** card on the right with its Boundary Application's criticality, status and owners. Its **Related** tab lists its Field Mappings.
- **A Field Mapping** shows a **Dependency Chain** card with its Object Mapping and Boundary Application. Its **Related** tab lists the other fields on the same Object Mapping.

Click a name in any of these lists or cards to move up or down the chain. Use the refresh button on **All Field Mappings** after someone edits a mapping.

## 3. Check impact before you change something

Do this before you delete a field, change a field's type, delete an object, or merge Accounts or Contacts.

| You're about to...         | Check                                                                                                                                                                                            |
| -------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Delete or change a field   | Boundary Search with the object **and** field. Look at **Is Critical** and the application's **Criticality**.                                                                                    |
| Delete an object           | Boundary Search with the object only. Every application listed depends on it.                                                                                                                    |
| Merge Accounts or Contacts | Boundary Search with the object, then open each application and check **Critical External Id Dependent**. Systems that store Salesforce record Ids break when the losing record's Id disappears. |
| Present impact to others   | The **Boundary Impact Dashboard** or the report (section 8).                                                                                                                                     |

### Boundary Impact Dashboard

1. Open the **Boundary Impact Dashboard** tab.
2. Choose an object in **Salesforce Object**. Only objects with at least one Object Mapping are listed.
3. The network graph on the left puts the object in the middle, with each connected application around it. Nodes are colored by criticality, and line styles show the data direction (Inbound, Outbound, Bidirectional). Click or press Enter on a node to open that application.
4. The panel on the right lists the same applications. Expand one to see its direction, pattern, sync frequency, owners and last validated date.
5. Use the **Criticality** and **Direction** filters to narrow either side. **Clear filters** shows everything again.

If more than 12 applications are connected, the graph shows the 12 most critical plus a **+N more** node. Click it to list the rest.

The dashboard works at object level. For a specific field, use Boundary Search or ask Claude.

### Ask Claude

If your admin has connected Claude to the tracker through the Salesforce Hosted MCP Server, you can ask in plain language. Name the tool in your question:

```text
Use the Check Boundary Application Impact tool: what breaks if I delete the Industry field on Account?
```

Claude runs the check as you, with your own Salesforce access, and lists the applications, their criticality, owners and whether the field is critical to each.

## 4. Read the results

A check ends in one of three ways:

| Result                                | What it means                                                     | What to do                                                                                                                   |
| ------------------------------------- | ----------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| **Impact found**                      | At least one application is recorded against the object or field. | Contact the technical and business owners of each application, starting with High criticality and fields marked Is Critical. |
| **Object tracked, field not tracked** | Applications use the object, but none of them record this field.  | The field may be safe, or nobody recorded field-level detail. Ask the owners of the applications that use the object.        |
| **Object not tracked**                | No application is recorded against the object at all.             | Nothing is recorded. If the object holds important data, ask around before you change it, and record what you find.          |

How much weight to give each application:

- **Criticality:** High means revenue or compliance impact. Medium and Low are less urgent but still need a heads-up.
- **Is Critical (on the field):** checked means changing or deleting the field breaks the integration. Unchecked means the field is optional or cosmetic for that system.
- **Status:** only **Active** integrations break today. **Planned** ones will need the field later. **Deprecated** ones may still be running, so check before assuming they're off.
- **Integration Pattern:** real-time and CDC integrations usually fail straight away. Batch integrations may fail silently until their next run, possibly overnight.
- **Last Validated Date:** a date more than six months old means the mapping may be out of date. Confirm it with the owner.

## 5. Record a new Boundary Application

You need the **Boundary Applications Admin** permission set.

1. Open the **Boundary Applications** tab and click **New**.
2. Fill in the required fields:
   - **Application Name**, for example `Northwind ERP`.
   - **Application Type**: Middleware, ERP, Marketing Automation, CPQ/Billing, Data Warehouse/BI, Support Tool, AppExchange Package, RPA or Custom API Consumer.
   - **Integration Pattern**: Real-time API, Batch/Scheduled, CDC/Platform Event, Outbound Message or Salesforce Connect.
   - **Direction**: Inbound (writes into Salesforce), Outbound (reads out) or Bidirectional.
   - **Criticality**: High, Medium or Low.
   - **Status**: Active, Deprecated or Planned.
3. Fill in the optional fields where you can: **Technical Owner**, **Business Owner**, **Integration User** (the Salesforce user the system logs in as), **Documentation Link**, and **Critical External Id Dependent** if the system stores Salesforce record Ids.
4. Click **Save**.

Owners matter: they're the people others contact when a change affects this application.

## 6. Add Object Mappings and Field Mappings

### Add an Object Mapping with its fields

1. Open the Boundary Application. On the **Related** tab, click **New** on the **Object Mappings** list. The application is filled in and locked.
   You can also click **New** on the **Object Mappings** tab and pick the application from a searchable list.
2. In **Salesforce Object**, start typing and pick the object. The list comes from your org, so you can't mistype a name.
3. In **Fields to Map**, move the fields the application uses to **Selected**.
4. In **Operation**, select every operation the application performs (for example Read and Upsert).
5. Choose a **Sync Frequency** and a **Last Validated Date**. All of these fields are required on this screen.
6. Click **Save**. You land on the new Object Mapping, with one Field Mapping per selected field.

### Mark the critical fields

Fields added from this screen start with **Is Critical** unchecked. For each field the integration can't work without:

1. Open the Object Mapping's **Related** tab and click the Field Mapping.
2. Click **Edit**, check **Is Critical**, and optionally add the **External System Field Name** and **Notes** (transformation logic, quirks).
3. Click **Save**.

A Field Mapping created with its own **New** button (not from the Object Mapping screen) starts with Is Critical **checked**. Uncheck it if the field isn't critical.

### Edit an Object Mapping

Click **Edit** on the Object Mapping. The same screen opens with the application and object shown read-only. You can change the operations, sync frequency, last validated date and the selected fields. Fields you add are created, and fields you remove are deleted along with their Field Mappings.

### Rules the screen enforces

- **One Object Mapping per application, object and operation set.** If Northwind ERP already has an Account mapping for Read and Upsert, you can't create a second one, but a separate Read-only mapping is allowed.
- **One Field Mapping per field per Object Mapping.** Selecting a field that's already mapped is rejected.

## 7. Keep the inventory current

The tracker is only as good as its records.

- **When an integration changes**, update its Object Mapping (Edit) and its fields.
- **When you confirm a mapping is still right**, update its **Last Validated Date**. Aim to review every mapping at least every six months. The Object Mappings list on each application shows the date, so stale ones are easy to spot.
- **When an integration is retired**, set the application's **Status** to Deprecated rather than deleting it. Deleting a Boundary Application also deletes all of its Object Mappings and Field Mappings.
- **When an owner leaves**, update Technical Owner and Business Owner.

## 8. Use the Dependencies by Object and Field report

The report lists every recorded dependency, grouped by object and then by field.

1. Open **Reports** from the App Launcher.
2. Open the folder **Boundary Tracker Reports** and the report **Dependencies by Object and Field**.
3. To focus on one object or field, open the filter panel and edit **Object API Name contains** or **Field API Name contains**, for example `Account` and `Industry`. Clear a filter's value to show everything again.

Each row shows the application, its criticality and status, the operations, the sync frequency, whether the field is critical, and the Field Mapping.

**Blank field rows.** A row with a blank field is an Object Mapping that records no matching field:

- With no field filter, it's an application that uses the object without any fields recorded (for example Summit Data Warehouse on Account).
- With a field filter, it's an application that uses the object but doesn't record that field. With Account and Industry, the three Industry rows are the applications that use Industry, and the blank-field rows are the other applications on Account. Those are the "object tracked, field not tracked" cases from section 4.

You can save your own copy of the report with **Save As**, in a folder you can write to.

## 9. What each permission set lets you do

| You can...                                                                    | Boundary Application User | Boundary Applications Admin |
| ----------------------------------------------------------------------------- | :-----------------------: | :-------------------------: |
| Open the app, the dashboard, Boundary Search and the records                  |            Yes            |             Yes             |
| Run the report                                                                |            Yes            |             Yes             |
| Ask Claude through the MCP connection                                         |            Yes            |             Yes             |
| Create, edit or delete Boundary Applications, Object Mappings, Field Mappings |            No             |             Yes             |
| Use the New and Edit Object Mapping screen                                    |            No             |             Yes             |

Everything runs as you. You only see records your Salesforce access allows, and nobody can use the tracker to see records they otherwise couldn't. Ask your Salesforce admin to assign a permission set.

## 10. Troubleshooting

| You see                                                                                              | Why                                                  | What to do                                                                                                            |
| ---------------------------------------------------------------------------------------------------- | ---------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| **No recorded dependency** in Boundary Search                                                        | Nothing recorded matches your search.                | Check the API name spelling (custom names end in `__c`), try part of the name, clear the filters. Then see section 4. |
| **No known Boundary Applications are tracked against this object yet.** on the dashboard             | Nothing is recorded for that object.                 | Same as above. Admins can click **Track a new Boundary Application** to start recording one.                          |
| "You do not have permission to view (or search) Boundary Application Tracker records..."             | You don't have a tracker permission set.             | Ask your admin for **Boundary Application User**.                                                                     |
| "Could not save the Object Mapping: you may not have permission to create or edit Object Mappings."  | You have read-only access.                           | Ask your admin for **Boundary Applications Admin** if you maintain the inventory.                                     |
| "An Object Mapping for this Boundary Application, object, and operation already exists (OM-0001)..." | That mapping is already recorded.                    | Open the record named in the message and edit it instead.                                                             |
| "These fields are already mapped under this Object Mapping: ..."                                     | A selected field already has a Field Mapping.        | Remove it from **Selected**; it's already recorded.                                                                   |
| "These fields were selected more than once: ..."                                                     | The same field was submitted twice.                  | Select it once and save again.                                                                                        |
| "Choose a ... before saving."                                                                        | A required choice is missing on the New/Edit screen. | Fill in the field named in the message.                                                                               |
| "This Object Mapping could not be found..."                                                          | The record was deleted, or you can't access it.      | Go back to the Boundary Application and check its Object Mappings list.                                               |
| Search says it is showing the first 500 dependencies                                                 | More than 500 rows matched.                          | Add a field name or a filter, or use the report.                                                                      |
| **All Field Mappings** doesn't show a change someone just made                                       | The list is cached.                                  | Click its refresh button.                                                                                             |
| The **All Applications** list view shows only some applications                                      | That list view shows only records you own.           | Use Boundary Search, or ask your admin to change the list view to show all records.                                   |
