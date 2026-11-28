# Handoff: tests, related data, search and report

Branch: `feature/tests-related-lists-search`. Org used for every check: the Developer Edition org with local alias `BAT` (Winter '27, API 68.0). Source API version stays at 66.0.

Exact outputs, coverage numbers and errors are in [VERIFIED_FACTS.md](VERIFIED_FACTS.md).

## What changed and why

### Part A: Apex and Jest tests

- `TestDataFactory` builds Boundary Applications, Object Mappings, Field Mappings and test users. Picklist values come from the field describe, so tests keep working if an admin renames a value.
- One test class per Apex class (9 test classes, 100 test methods). Each covers positive, negative and bulk (251 records) cases with `Assert` methods, plus `System.runAs` checks with a user who has only `Boundary_Application_User`, a user with only `Boundary_Applications_Admin`, and a user with no tracker access.
- Jest tests for all 8 LWCs (63 tests), with Apex and LDS wires mocked.
- `jest.config.js` now ignores `.claude/`, `.sf/` and `.sfdx/` so copied skill examples never run as tests.
- The five existing LWCs moved from the deprecated `if:true`/`if:false` to `lwc:if`/`lwc:else`. The platform compiler accepted them on deploy and their Jest tests pass.

### Part B: the dependency chain on every record page

- Three Lightning record pages, created with `sf template generate flexipage` as the FlexiPage skill requires, then edited. Each is the desktop org default through a `View` action override of type `Flexipage` in the object metadata. I retrieved the objects afterwards and confirmed the assignment in the org.
- **Grandchild Field Mappings on the Boundary Application:** a reusable LWC, `boundaryRelatedFieldMappings`, backed by `BoundaryRelatedDataController` (cacheable, user mode, critical first, 1,000-row cap). I chose this over a duplicate lookup field because a standard related list can only show direct children, and a second lookup would have to be kept in sync with the master-detail chain. The same component shows children on an Object Mapping and siblings on a Field Mapping.
- **Parents on Object Mapping and Field Mapping:** a small LWC, `boundaryParentChain`, using LDS `getRecord` with spanning `optionalFields`. I chose it over formula fields because it needs no new fields, no field permissions and no Apex, respects field-level security automatically, and one component serves both objects.
- Sibling Field Mappings are on the Field Mapping page's Related tab. Sibling counts are small, so the list doesn't add much noise, and it reuses the same component.
- Compact layouts for all three objects. `Operation__c` is not in the Object Mapping compact layout, because the deploy rejected it: `Cannot use item: Operation__c in a compact layout`. Multi-select picklists are not allowed there.
- Boundary Application page layout is now in source, built from the org's layout, with an Object Mappings related list (object, operations, sync frequency, last validated). The Object Mapping layout now shows Sync Frequency and Last Validated Date, which were missing.
- Both permission sets get access to `BoundaryRelatedDataController`.

### Part C: Boundary Search and the report

- `BoundaryImpactQueryService.searchDependencies` keeps all entry points on one query class. It does partial, case-insensitive LIKE on stored API names, escapes `%`, `_` and backslash, passes user input only as bind variables through `Database.queryWithBinds(..., AccessLevel.USER_MODE)`, checks Criticality and Status against the field describe, and caps results at 500 rows.
- `BoundarySearchController` and the `boundarySearch` LWC: debounced inputs, filter options read from picklist metadata through LDS, a sortable datatable, a "No recorded dependency" empty state and a row-limit message.
- `Boundary_Search` App Page and tab, added to the app and both permission sets.
- Custom report type `Boundary_Apps_with_Object_and_Field_Mappings`. Boundary Application to Object Mapping is an inner join: an application with no mappings records no dependency. Object Mapping to Field Mapping is an outer join: object-level mappings without fields still appear. Inner then outer is allowed.
- Report `Dependencies by Object and Field` in the public folder `Boundary Tracker Reports` (View for All Internal Users). It's a summary report grouped by object then field, time frame All Time, with editable "contains" filters on Object API Name and Field API Name.
- `RunReports` added to both permission sets, so a user with only a tracker permission set and the Minimum Access profile can run the report. This adds a capability. It does not widen data access: reports only show records the user can already read.
- Sample data: `scripts/apex/seed-sample-data.apex` and `scripts/apex/delete-sample-data.apex`. I used anonymous Apex rather than tree import, as the data skill recommends for a reusable parent, child and grandchild seed, so the script can replace only its own records by name.

## Bugs found by the tests, and how each was fixed

I wrote all the tests first and ran them against the unchanged code: 86% pass, 10 failing methods. Each fix below matches failing tests; two of those failures were in the tests themselves (noted under bug 3). The exact failure messages are in VERIFIED_FACTS.md.

1. **Invocable action hit the SOQL limit in bulk.** `BoundaryImpactService` ran one query per request. 251 requests failed with `System.LimitException: Too many SOQL queries: 101`. **Fix:** a bulk `BoundaryImpactQueryService.findBoundaryMappings(List<ImpactRequest>)` answers every request with one query. The single-request method delegates to it, so the REST resource and LWC controller share the same path. The test asserts exactly 1 query for 251 requests.
2. **The duplicate check on update never ran.** The Edit screen deliberately leaves out `Boundary_Application__c` (a non-reparentable master-detail can't be written in user mode). So `assertNoDuplicate` compared against a null parent and never found a duplicate, and editing a mapping into a duplicate was allowed. **Fix:** on update, identity fields that weren't sent are read from the saved record, using `SObject.isSet()`.
3. **Updates from records queried without the parent field threw `SObjectException`.** Two tests failed with `SObject row was retrieved via SOQL without querying the requested field`. This was a side effect of bug 2, and the same `isSet()` fix resolves it.
4. **Edit screen threw a raw `QueryException` for a deleted or inaccessible record.** **Fix:** `getObjectMappingForEdit` returns an `AuraHandledException`: "This Object Mapping could not be found. It may have been deleted, or you may not have access to it."
5. **The same field twice in one request created two Field Mappings.** **Fix:** `FieldMappingCreatorController` rejects repeats inside the request: "These fields were selected more than once: ...".
6. **A duplicate under a second Object Mapping in the same request was missed.** The check only queried the first record's Object Mapping. **Fix:** one bulk query across every Object Mapping in the request, matched in memory on Object Mapping plus field API name (case-insensitive).
7. **Save errors showed raw platform text,** for example `Insert failed. First exception on row 0; first error: REQUIRED_FIELD_MISSING ...`. **Fix:** `DmlException` messages use `getDmlMessage(0)`, and other failures get a plain "you may not have permission" message.
8. **`BoundaryImpactController` passed raw `QueryException`s to the LWCs.** A user without access saw internal text such as `sObject type 'Object_Mapping__c' is not supported`. **Fix:** both methods throw an `AuraHandledException` that says which permission set to ask for.

Found after Part C, by running the report through the Analytics REST API:

9. **The report showed only 15 of 59 rows.** With no time frame in the metadata, the platform defaulted the report to `Last_Validated_Date__c` = `THIS_FISCAL_QUARTER`, which hid every mapping validated before October. **Fix:** an explicit All Time time frame (`INTERVAL_CUSTOM` with no dates). I confirmed it now returns 59 rows, which matches a direct SOQL count.

Refactor, not a bug fix: `SchemaDiscoveryService` no longer wraps `getLabel()` in try/catch. The class's own comment says broken translations return a placeholder label rather than throwing, and `sanitizeLabel` already handles that placeholder. This took the class from 88% to 94% coverage. The `getDescribe()` try/catch blocks are unchanged.

## Security model

I didn't change it. Read-only users can't create, edit or delete mappings, because every write uses `AccessLevel.USER_MODE`. `ObjectMappingCreatorControllerTest` and `FieldMappingCreatorControllerTest` prove this with `System.runAs` and a `Boundary_Application_User`-only user, and also prove an admin-set user can create.

## How to run the demo

```bash
git checkout feature/tests-related-lists-search
sf project deploy start --target-org BAT \
  --source-dir force-app/main/default/applications --source-dir force-app/main/default/aura \
  --source-dir force-app/main/default/classes --source-dir force-app/main/default/flexipages \
  --source-dir force-app/main/default/layouts --source-dir force-app/main/default/lwc \
  --source-dir force-app/main/default/objects --source-dir force-app/main/default/permissionsets \
  --source-dir force-app/main/default/reportTypes --source-dir force-app/main/default/reports \
  --source-dir force-app/main/default/tabs
sf apex run --file scripts/apex/seed-sample-data.apex --target-org BAT
```

Then open the **Boundary Application Tracker** app. The MCP server definition and External Client App aren't in that deploy list. Leave them as they are in the org.

## Shot list for recording

1. **Record page chain**
   1. Boundary Applications tab, open **Northwind ERP**. The highlights show High, Active, ERP and the owners.
   2. The Related tab opens first: the Object Mappings related list (Account, Opportunity, Case), then **All Field Mappings (9)** with the five critical fields at the top.
   3. Click **OM** for Account (the Object Mapping link in the table). The Dependency Chain card shows Northwind ERP, High, Active and the owners. The Related tab shows its 4 Field Mappings.
   4. Click the **Industry** Field Mapping. The Dependency Chain card shows the Object Mapping (Account, Read, Upsert) and Northwind ERP. The Related tab shows the 3 other Account fields.
2. **Boundary Search**
   1. Type `Account`: every application on Account, critical rows first. Point out the Summit Data Warehouse "object level" row.
   2. Add field `Industry`: 3 rows. Brightwave Marketing Automation marks it critical; Northwind ERP and Marketo don't.
   3. Type a name with no match, for example `Invoice__c`: **No recorded dependency**, and explain the known-impact-only message.
   4. Type `%` in the object box: no rows, because `%` is matched literally. Then type `_` in the field box: only custom fields whose API names contain an underscore.
3. **Report:** open Reports, Boundary Tracker Reports, **Dependencies by Object and Field**. Show the object groups, then edit the Object API Name filter to `Account` and the Field API Name filter to `Industry`. Explain the blank-field rows: applications that use Account but record no Industry dependency.
4. **MCP impact check from Claude:** ask Claude _"Use the Check Boundary Application Impact tool: what breaks if I delete the Industry field on Account?"_ It should name the same three applications and say Brightwave Marketing Automation treats the field as critical.

## Open items

These are untested or need a re-test before recording:

- **Nothing was checked in a browser.** I had no browser access. I verified the pages, search and report through Apex, the UI API, the Analytics REST API, Jest and deploy results, not by looking at the screens. Before recording, click through steps 1 to 3 of the shot list once.
- **I didn't log in as a read-only user.** Read-only behaviour is proven by `System.runAs` tests only. To check it live, create or pick a user with the Minimum Access profile plus `Boundary_Application_User` and use Setup's **Login** link on that user. Confirm the three pages, the search and the report open, and that New and Edit on Object Mapping fail with a permission message.
- **The MCP impact check (shot list step 4) wasn't run in this session.** The `boundary-app-tracker` MCP connection here needs authorization. The invocable action behind it is covered by `BoundaryImpactServiceTest`, but its query path changed (bug 1), so re-test it from Claude before recording.
- **Phone record pages:** the pages are the desktop default only. The phone activation steps are in README.md and weren't tested.
- **`getRecordUi`:** the impact panel and network graph still use the `getRecordUi` wire adapter. I believe it's deprecated, but I couldn't confirm in the official docs (developer.salesforce.com returned HTTP 403 to my fetches), so I left it unchanged.
- **Existing Aura controller lint errors:** `npx eslint` reports `vars-on-top`, `no-unused-expressions` and an unknown-rule error in `ObjectMappingNewOverrideController.js`. They existed before this branch and I didn't change that file.
- **Em dash exception:** two `@InvocableVariable` descriptions in `BoundaryImpactService.cls` still contain em dashes. They're MCP and Flow-facing text from before this branch, so I left them unchanged rather than alter what the Hosted MCP tool shows.
- **`package-lock.json`** was created by `npm install` and isn't committed. Commit it if you want reproducible Jest installs.
- **Salesforce skills** are installed in `.claude/skills/` (gitignored, along with `skills-lock.json`).

Tested on Salesforce Winter '27 (org API 68.0), source API version 66.0, Salesforce CLI 2.156.8, Node 20.17.0.
