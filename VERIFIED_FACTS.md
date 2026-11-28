# Verified facts

Everything here comes from a command I ran against the Developer Edition org with local alias `BAT`, unless it is marked **docs only**. Where a fact comes from documentation or the Salesforce skills and wasn't proven in the org, it says so.

- Org release: **Winter '27**. `GET /services/data/` lists `{"label": "Winter '27", "version": "68.0"}` as the latest release.
- Source API version: **66.0** (`sfdx-project.json`, every class and component meta file).
- Tools: Salesforce CLI `@salesforce/cli/2.156.8`, Node `v20.17.0`, `@salesforce/sfdx-lwc-jest` 7.9.0.
- Date of the runs: 2026-11-28.

## Deploys

Each changed folder was deployed by source path with `sf project deploy start -o BAT -d <path> --test-level NoTestRun`. Final redeploy of each folder after the Prettier formatting:

| Path                                  | Result    | Deploy ID          |
| ------------------------------------- | --------- | ------------------ |
| force-app/main/default/classes        | Succeeded | 0Affj00000bN1yzCAC |
| force-app/main/default/lwc            | Succeeded | 0Affj00000bN273CAC |
| force-app/main/default/layouts        | Succeeded | 0Affj00000bMvjuCAC |
| force-app/main/default/objects        | Succeeded | 0Affj00000bN2ILCA0 |
| force-app/main/default/flexipages     | Succeeded | 0Affj00000bN2QPCA0 |
| force-app/main/default/tabs           | Succeeded | 0Affj00000bMxliCAC |
| force-app/main/default/applications   | Succeeded | 0Affj00000bN2a5CAC |
| force-app/main/default/permissionsets | Succeeded | 0Affj00000bN2gXCAS |
| force-app/main/default/reportTypes    | Succeeded | 0Affj00000bN2obCAC |
| force-app/main/default/reports        | Succeeded | 0Affj00000bN2tRCAS |

After that, the report (time frame and description) and the comment-only class and LWC changes were deployed again, both with `Status: Succeeded`.

Errors seen on the way, and what I changed:

- Dry run of Part B: `CompactLayout Object_Mapping__c.Object_Mapping_Compact: Cannot use item: Operation__c in a compact layout (178:21)`. I removed the multi-select picklist from the compact layout.
- Dry run of Part B: `An object 'boundarySearch' of type LightningComponentBundle was named in package.xml, but was not found in zipped directory`. That was an empty folder I had created early; I removed it.
- I never deployed or changed the MCP server definition or the External Client App metadata.

## Apex tests

Command: `sf apex run test --test-level RunLocalTests --code-coverage --result-format human --wait 20 -o BAT`

Final run (Test Run Id `707fj00001OZcu1`), on the code as committed:

```
Outcome              Passed
Tests Ran            108
Pass Rate            100%
Fail Rate            0%
Org Wide Coverage    97%
```

Per-class coverage:

```
CLASSES                         PERCENT  UNCOVERED LINES
BoundaryImpactController        100%
BoundaryImpactQueryService      100%
BoundaryImpactService           100%
BoundaryImpactMcpResource       95%      41,42,43,44,146
SchemaDiscoveryService          94%      21,22,61,62
FieldMappingCreatorController   100%
ObjectMappingCreatorController  91%      107,108,129,132,137,...
BoundaryRelatedDataController   100%
BoundarySearchController        100%
```

"Tests Ran 108" is the CLI's count. The org's `ApexTestRunResult` for the same run reports `MethodsCompleted 100, MethodsFailed 0`. The source has exactly 100 test methods; the other 8 counted by the CLI are the `@TestSetup` methods in 8 of the 9 test classes.

Uncovered lines, and why they're left:

- `BoundaryImpactMcpResource` 41 to 44: the generic `catch (Exception)` that returns 500. No test input reaches it.
- `BoundaryImpactMcpResource` 146: the empty-list branch of `joinNames`, which no caller reaches.
- `SchemaDiscoveryService` 21, 22, 61, 62: the `catch` blocks around `getDescribe()`, kept for managed-package objects that fail to describe.
- `ObjectMappingCreatorController` 107 and 108: the generic `catch (Exception)` on update. 129 to 137 and beyond: `isSet()` branches for identity fields the caller didn't send, where every test sends all three or only the parent. The run output truncates the list after 137.

### Before the fixes

The same tests run against the original classes (all test classes except `BoundaryRelatedDataControllerTest` and `BoundarySearchControllerTest`, which didn't exist yet): `Outcome Failed, Tests Ran 72, Pass Rate 86%, Org Wide Coverage 96%`. Failing methods, verbatim:

```
FieldMappingCreatorControllerTest.shouldBlockCreate_WhenDuplicateIsUnderSecondObjectMapping  System.AssertException: Assertion Failed: Instance expected to be a non null value: Account.Name is already mapped even though it is not the first record
FieldMappingCreatorControllerTest.shouldBlockCreate_WhenSameFieldRepeatedInInput             System.AssertException: Assertion Failed: Instance expected to be a non null value: The same field twice in one request is a duplicate
BoundaryImpactServiceTest.shouldAnswerEveryRequest_WhenCalledWithBulkRequests               System.LimitException: Too many SOQL queries: 101
ObjectMappingCreatorControllerTest.shouldBlockUpdate_WhenChangeCreatesDuplicate              System.AssertException: Assertion Failed: Assertion failed: Expected duplicate error
ObjectMappingCreatorControllerTest.shouldThrowAuraHandledException_WhenEditRecordMissing     System.QueryException: List has no rows for assignment to SObject
ObjectMappingCreatorControllerTest.shouldThrowFriendlyError_WhenRequiredFieldMissing         System.AssertException: Assertion Failed: No raw status codes in the message: Could not save the Object Mapping: Insert failed. First exception on row 0; first error: REQUIRED_FIELD_MISSING, Required fields are missing: [Operation__c]: [Operation__c]
ObjectMappingCreatorControllerTest.shouldThrowFriendlyError_WhenUpdateFails                  System.SObjectException: SObject row was retrieved via SOQL without querying the requested field: Object_Mapping__c.Boundary_Application__c
ObjectMappingCreatorControllerTest.shouldUpdateMapping_WhenIdentityUnchanged                 System.SObjectException: SObject row was retrieved via SOQL without querying the requested field: Object_Mapping__c.Boundary_Application__c
BoundaryImpactControllerTest.shouldThrowAuraHandledException_WhenImpactUserHasNoAccess       System.QueryException: Variable does not exist: tmpVar1
BoundaryImpactControllerTest.shouldThrowAuraHandledException_WhenObjectListUserHasNoAccess   System.QueryException: sObject type 'Object_Mapping__c' is not supported. ...
```

### Behaviour proven by the tests in this org

- Bulk: 251 invocable requests are answered with `Limits.getQueries() == 1`.
- The SOQL `=` comparison on the multi-select `Operation__c` matches `Upsert;Read` against a saved `Read;Upsert`, so the duplicate check doesn't depend on value order.
- LIKE with bind variables honours backslash escapes. In `BoundarySearchControllerTest`, field search `y_I` returns only `Legacy_Id__c` and not `LegacyXId__c`, and object search `%` returns 0 rows.
- A user with the Minimum Access profile plus only `Boundary_Application_User` can read through every read path (impact query, REST, related data, search), and cannot create or delete Object Mappings or Field Mappings: an `AuraHandledException` is thrown and no records change.
- A user with no tracker permission set gets `QueryException` from user-mode queries, 403 from the REST resource, and `AuraHandledException` from every `@AuraEnabled` method.

## Check-only deploy (production gate)

Command, with every source folder except `mcpServerDefinitions`, `externalClientApps` and the three `extlClntApp*` folders. The empty `contentassets`, `staticresources` and `triggers` folders were also left out.

```
sf project deploy validate --source-dir force-app/main/default/applications --source-dir force-app/main/default/aura --source-dir force-app/main/default/classes --source-dir force-app/main/default/flexipages --source-dir force-app/main/default/layouts --source-dir force-app/main/default/lwc --source-dir force-app/main/default/objects --source-dir force-app/main/default/permissionsets --source-dir force-app/main/default/reportTypes --source-dir force-app/main/default/reports --source-dir force-app/main/default/tabs --test-level RunLocalTests --target-org BAT --wait 30
```

Result:

```
Running Tests: Successful: 100/100 (100%)
Status: Succeeded
Deploy ID: 0Affj00000bN3EPCA0
Elapsed Time: 1m 34.55s
```

This validate ran before the final comment-only edits and the report time-frame fix. Those didn't change any Apex logic, and the final RunLocalTests run above covers the committed code.

## Jest

Command: `npm run test:unit`

```
Test Suites: 8 passed, 8 total
Tests:       63 passed, 63 total
```

Coverage, measured with `npx sfdx-lwc-jest --coverage -- --collectCoverageFrom='force-app/main/default/lwc/**/*.js' --collectCoverageFrom='!**/__tests__/**'`. The repo's `npm run test:unit:coverage` printed 0% because no files were collected. All files: statements 94.67%, branches 79.1%, functions 97.23%, lines 94.29%. By component (lines): boundaryImpactDashboard 100, boundaryImpactPanel 96.77, boundaryNetworkGraph 92.08, boundaryParentChain 97.61, boundaryRelatedFieldMappings 97.87, boundarySearch 98.03, objectMappingCreator 89.61.

`npx eslint "force-app/main/default/lwc/**/*.js"`: no errors.

## Record page assignment

I retrieved `CustomObject` metadata for the three objects after deploy:

```
Boundary_Application__c  View: Boundary_Application_Record_Page Large   compact: Boundary_Application_Compact
Field_Mapping__c         View: Field_Mapping_Record_Page Large          compact: Field_Mapping_Compact
Object_Mapping__c        View: Object_Mapping_Record_Page Large         compact: Object_Mapping_Compact
```

- **Docs only:** that Setup shows these pages as "Org Default", and that phones keep the system page. I didn't check either in a browser.

## Sample data

`sf apex run --file scripts/apex/seed-sample-data.apex -o BAT`, run twice:

```
Sample data created: 3 Boundary Applications, 8 Object Mappings, 22 Field Mappings.
```

After the second run, Field Mappings per sample application were Northwind ERP 9, Brightwave Marketing Automation 6, Summit Data Warehouse 7, and the org had 17 Boundary Applications (14 existing plus 3 sample). That proves the re-run replaced the sample records instead of duplicating them.

## Demo checks

These were run through the same Apex the components call (anonymous Apex as the admin user), the UI API and the Analytics REST API. **No screen was looked at in a browser.**

Record page data (`BoundaryRelatedDataController.getRelatedFieldMappings`):

```
BA Northwind ERP field mappings (9): Account.AccountNumber*, Account.Name*, Case.Status*, Opportunity.Amount*, Opportunity.StageName*, Account.BillingCity, Account.Industry, Case.Subject, Opportunity.CloseDate
OM OM-0043 children: 4
FM FM-0054 siblings: 3
```

(`*` = Is Critical; critical rows sort first.)

Parent chain, read through `GET /ui-api/records/{FieldMappingId}` with the same spanning fields the `boundaryParentChain` component requests:

```
FM Field_Mapping__c -> OM OM-0043 Account Read;Upsert -> APP Northwind ERP High Active tech owner set: True
```

Boundary Search (`BoundarySearchController.searchDependencies`). The results include the 14 applications that were already in the org.

```
object="Account" field=""            rows=24 limitReached=false
object="Account" field="Industry"    rows=3  (Brightwave Marketing Automation Industry*, Marketo Industry, Northwind ERP Industry)
object="Zzz_No_Match__c" field=""    rows=0
object="%" field=""                  rows=0
object="" field="_"                  rows=1  (Marketo:Account.UpsellOpportunity__c*)
object="Acc%_" field=""              rows=0
```

No Object Mapping matches `Invoice__c` (SOQL count 0), so it works as the no-match example on camera.

Report, run with `GET` and `POST /analytics/reports/{id}?includeDetails=true`:

- First run, before the fix: the report's `standardDateFilter` was `{'column': 'Object_Mapping__c.Last_Validated_Date__c', 'durationValue': 'THIS_FISCAL_QUARTER'}`, which the platform applied because the metadata had no time frame, and the grand total was 15 rows. Fixed with `INTERVAL_CUSTOM` and no dates. The report now reads `durationValue: CUSTOM, startDate: None, endDate: None`.
- Saved filters (blank): 59 rows, which matches SOQL: 44 Field Mappings plus 15 Object Mappings without Field Mappings.
- Runtime filter object `Account`: 24 rows (matches Boundary Search). Fields: `-`, AccountNumber, AnnualRevenue, BillingCity, BillingPostalCode, Industry, Name, Phone, UpsellOpportunity__c, Website.
- Runtime filters object `Account` and field `Industry`: 18 rows, with 3 under `Industry` (Marketo, Northwind ERP, Brightwave Marketing Automation) and 15 under `-`. Those 15 are Account mappings that record no Industry field, kept by the outer join.
- Runtime filter object `Zzz_No_Match__c`: 0 rows.
- Both filters report `isRunPageEditable: True`.

## Not verified

- **Browser:** I didn't view any page, the search tab or the report in Lightning Experience.
- **Read-only login:** I didn't log in as a user with only `Boundary_Application_User`. That behaviour is proven by `System.runAs` tests only.
- **MCP:** I didn't run the impact check from Claude through the Hosted MCP server in this session.
- **Docs only:** whether `getRecordUi` is deprecated. My fetches of developer.salesforce.com returned HTTP 403, so I didn't change it.
- **Docs only:** the phone activation click path in README.md.
