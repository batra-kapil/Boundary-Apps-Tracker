/**
 * Tests for BoundaryImpactQueryService.findBoundaryMappings.
 *
 * Data set (from setupData):
 *   High app   -> Account mapping -> Name (critical), Industry (not critical)
 *   Medium app -> Account mapping -> Industry (critical)
 *   Medium app -> Contact mapping -> no field mappings
 */
@isTest
private class BoundaryImpactQueryServiceTest {
  private static final String HIGH_APP = 'Test App High 0';
  private static final String MEDIUM_APP = 'Test App Medium 0';

  @TestSetup
  static void setupData() {
    Boundary_Application__c highApp = TestDataFactory.createBoundaryApplication(
      'High',
      true
    );
    Boundary_Application__c mediumApp = TestDataFactory.createBoundaryApplication(
      'Medium',
      true
    );

    Object_Mapping__c highAccount = TestDataFactory.createObjectMapping(
      highApp,
      'Account',
      true
    );
    Object_Mapping__c mediumAccount = TestDataFactory.createObjectMapping(
      mediumApp,
      'Account',
      true
    );
    TestDataFactory.createObjectMapping(mediumApp, 'Contact', true);

    TestDataFactory.createFieldMappings(
      highAccount,
      new List<String>{ 'Name' },
      true,
      true
    );
    TestDataFactory.createFieldMappings(
      highAccount,
      new List<String>{ 'Industry' },
      false,
      true
    );
    TestDataFactory.createFieldMappings(
      mediumAccount,
      new List<String>{ 'Industry' },
      true,
      true
    );
  }

  private static Map<String, BoundaryImpactQueryService.BoundaryMappingRow> byApplicationName(
    List<BoundaryImpactQueryService.BoundaryMappingRow> rows
  ) {
    Map<String, BoundaryImpactQueryService.BoundaryMappingRow> rowsByName = new Map<String, BoundaryImpactQueryService.BoundaryMappingRow>();
    for (BoundaryImpactQueryService.BoundaryMappingRow row : rows) {
      rowsByName.put(row.applicationName, row);
    }
    return rowsByName;
  }

  @isTest
  static void shouldReturnOneRowPerObjectMapping_WhenObjectLevelCheck() {
    Test.startTest();
    List<BoundaryImpactQueryService.BoundaryMappingRow> rows = BoundaryImpactQueryService.findBoundaryMappings(
      'Account',
      null
    );
    Test.stopTest();

    Assert.areEqual(2, rows.size(), 'Two applications map Account');
    Map<String, BoundaryImpactQueryService.BoundaryMappingRow> rowsByName = byApplicationName(
      rows
    );
    BoundaryImpactQueryService.BoundaryMappingRow high = rowsByName.get(
      HIGH_APP
    );
    Assert.isNotNull(high, 'High app row should be returned');
    Assert.areEqual(
      'High',
      high.criticality,
      'Criticality copied from the application'
    );
    Assert.areEqual(
      'Account',
      high.objectApiName,
      'Object API name copied from the mapping'
    );
    Assert.areEqual(
      UserInfo.getName(),
      high.technicalOwnerName,
      'Technical owner name resolved'
    );
    Assert.areEqual(
      UserInfo.getUserEmail(),
      high.businessOwnerEmail,
      'Business owner email resolved'
    );
    Assert.areEqual(
      Date.today(),
      high.lastValidatedDate,
      'Last validated date copied'
    );
    Assert.isNull(high.fieldApiName, 'Object-level rows carry no field detail');
    Assert.isNull(
      high.isCriticalField,
      'Object-level rows carry no Is Critical flag'
    );
  }

  @isTest
  static void shouldReturnOneRowPerFieldMapping_WhenFieldLevelCheck() {
    Test.startTest();
    List<BoundaryImpactQueryService.BoundaryMappingRow> rows = BoundaryImpactQueryService.findBoundaryMappings(
      'Account',
      'Industry'
    );
    Test.stopTest();

    Assert.areEqual(2, rows.size(), 'Both applications map Account.Industry');
    Map<String, BoundaryImpactQueryService.BoundaryMappingRow> rowsByName = byApplicationName(
      rows
    );
    Assert.areEqual(
      false,
      rowsByName.get(HIGH_APP).isCriticalField,
      'Industry is not critical for the High app'
    );
    Assert.areEqual(
      true,
      rowsByName.get(MEDIUM_APP).isCriticalField,
      'Industry is critical for the Medium app'
    );
    Assert.areEqual(
      'Industry',
      rowsByName.get(MEDIUM_APP).fieldApiName,
      'Field API name copied'
    );
    Assert.areEqual(
      'ext_Industry',
      rowsByName.get(MEDIUM_APP).externalSystemFieldName,
      'External name copied'
    );
  }

  @isTest
  static void shouldOnlyReturnApplicationsMappingThatField_WhenFieldMappedOnce() {
    List<BoundaryImpactQueryService.BoundaryMappingRow> rows = BoundaryImpactQueryService.findBoundaryMappings(
      'Account',
      'Name'
    );

    Assert.areEqual(1, rows.size(), 'Only the High app maps Account.Name');
    Assert.areEqual(HIGH_APP, rows[0].applicationName, 'High app returned');
    Assert.areEqual(
      true,
      rows[0].isCriticalField,
      'Name is critical for the High app'
    );
  }

  @isTest
  static void shouldMatchIgnoringCase_WhenInputIsLowercase() {
    List<BoundaryImpactQueryService.BoundaryMappingRow> rows = BoundaryImpactQueryService.findBoundaryMappings(
      'account',
      'industry'
    );

    Assert.areEqual(2, rows.size(), 'API name lookups are case-insensitive');
  }

  @isTest
  static void shouldReturnObjectRowWithoutFields_WhenMappingHasNoFieldMappings() {
    List<BoundaryImpactQueryService.BoundaryMappingRow> rows = BoundaryImpactQueryService.findBoundaryMappings(
      'Contact',
      null
    );

    Assert.areEqual(1, rows.size(), 'One application maps Contact');
    Assert.areEqual(
      MEDIUM_APP,
      rows[0].applicationName,
      'Medium app maps Contact'
    );
  }

  @isTest
  static void shouldReturnEmpty_WhenFieldNotTracked() {
    List<BoundaryImpactQueryService.BoundaryMappingRow> rows = BoundaryImpactQueryService.findBoundaryMappings(
      'Account',
      'Phone'
    );

    Assert.areEqual(0, rows.size(), 'Account.Phone has no field mappings');
  }

  @isTest
  static void shouldReturnEmpty_WhenObjectNotTracked() {
    List<BoundaryImpactQueryService.BoundaryMappingRow> rows = BoundaryImpactQueryService.findBoundaryMappings(
      'Opportunity',
      null
    );

    Assert.areEqual(0, rows.size(), 'Opportunity has no object mappings');
  }

  @isTest
  static void shouldReturnEmpty_WhenObjectBlank() {
    List<BoundaryImpactQueryService.BoundaryMappingRow> rows = BoundaryImpactQueryService.findBoundaryMappings(
      '  ',
      'Name'
    );

    Assert.areEqual(0, rows.size(), 'Blank object returns no rows');
  }

  @isTest
  static void shouldReturnEmpty_WhenObjectNull() {
    List<BoundaryImpactQueryService.BoundaryMappingRow> rows = BoundaryImpactQueryService.findBoundaryMappings(
      null,
      null
    );

    Assert.areEqual(0, rows.size(), 'Null object returns no rows');
  }

  @isTest
  static void shouldReturnNullOwnerDetails_WhenOwnersNotSet() {
    Boundary_Application__c application = [
      SELECT Id
      FROM Boundary_Application__c
      WHERE Name = :HIGH_APP
    ];
    application.Technical_Owner__c = null;
    application.Business_Owner__c = null;
    update application;

    List<BoundaryImpactQueryService.BoundaryMappingRow> rows = BoundaryImpactQueryService.findBoundaryMappings(
      'Account',
      'Name'
    );

    Assert.isNull(rows[0].technicalOwnerName, 'No technical owner name');
    Assert.isNull(rows[0].technicalOwnerEmail, 'No technical owner email');
    Assert.isNull(rows[0].businessOwnerName, 'No business owner name');
    Assert.isNull(rows[0].businessOwnerEmail, 'No business owner email');
  }

  @isTest
  static void shouldReturnAllRows_WhenBulkMappingsExist() {
    Integer bulkCount = 251;
    List<Boundary_Application__c> applications = TestDataFactory.createBoundaryApplications(
      bulkCount,
      'Low',
      true
    );
    List<Object_Mapping__c> mappings = TestDataFactory.createObjectMappings(
      applications,
      'Case',
      'Read',
      true
    );
    List<Field_Mapping__c> fieldMappings = new List<Field_Mapping__c>();
    for (Object_Mapping__c mapping : mappings) {
      fieldMappings.addAll(
        TestDataFactory.createFieldMappings(
          mapping,
          new List<String>{ 'Subject' },
          true,
          false
        )
      );
    }
    insert fieldMappings;

    Test.startTest();
    List<BoundaryImpactQueryService.BoundaryMappingRow> objectRows = BoundaryImpactQueryService.findBoundaryMappings(
      'Case',
      null
    );
    List<BoundaryImpactQueryService.BoundaryMappingRow> fieldRows = BoundaryImpactQueryService.findBoundaryMappings(
      'Case',
      'Subject'
    );
    Test.stopTest();

    Assert.areEqual(
      bulkCount,
      objectRows.size(),
      'One object row per Case mapping'
    );
    Assert.areEqual(
      bulkCount,
      fieldRows.size(),
      'One field row per Case.Subject mapping'
    );
  }

  @isTest
  static void shouldAnswerEachRequestInOrder_WhenBulkCall() {
    List<BoundaryImpactQueryService.ImpactRequest> requests = new List<BoundaryImpactQueryService.ImpactRequest>{
      new BoundaryImpactQueryService.ImpactRequest('Account', 'Name'),
      null,
      new BoundaryImpactQueryService.ImpactRequest('Contact', null),
      new BoundaryImpactQueryService.ImpactRequest('Opportunity', 'StageName'),
      new BoundaryImpactQueryService.ImpactRequest('Account', null)
    };

    Test.startTest();
    List<List<BoundaryImpactQueryService.BoundaryMappingRow>> results = BoundaryImpactQueryService.findBoundaryMappings(
      requests
    );
    Integer queriesUsed = Limits.getQueries();
    Test.stopTest();

    Assert.areEqual(5, results.size(), 'One result per request');
    Assert.areEqual(1, results[0].size(), 'Account.Name');
    Assert.areEqual(0, results[1].size(), 'Null request returns empty');
    Assert.areEqual(1, results[2].size(), 'Contact object-level');
    Assert.areEqual(0, results[3].size(), 'Opportunity not tracked');
    Assert.areEqual(2, results[4].size(), 'Account object-level');
    Assert.areEqual(1, queriesUsed, 'All requests answered with one query');
  }

  @isTest
  static void shouldReturnEmptyList_WhenBulkRequestsNull() {
    List<BoundaryImpactQueryService.ImpactRequest> requests = null;

    Assert.areEqual(
      0,
      BoundaryImpactQueryService.findBoundaryMappings(requests).size(),
      'Null list returns no results'
    );
  }

  @isTest
  static void shouldPopulateRecordReferences_WhenFieldRowReturned() {
    Field_Mapping__c nameMapping = [
      SELECT Id, Name, Object_Mapping__c, Object_Mapping__r.Name
      FROM Field_Mapping__c
      WHERE Field_API_Name__c = 'Name'
    ];

    BoundaryImpactQueryService.BoundaryMappingRow row = BoundaryImpactQueryService.findBoundaryMappings(
      'Account',
      'Name'
    )[0];

    Assert.areEqual(nameMapping.Id, row.fieldMappingId, 'Field Mapping Id');
    Assert.areEqual(
      nameMapping.Name,
      row.fieldMappingName,
      'Field Mapping name'
    );
    Assert.areEqual(
      nameMapping.Object_Mapping__c,
      row.objectMappingId,
      'Object Mapping Id'
    );
    Assert.areEqual(
      nameMapping.Object_Mapping__r.Name,
      row.objectMappingName,
      'Object Mapping name'
    );
    Assert.areEqual('Read', row.operation, 'Operation copied');
  }

  @isTest
  static void shouldReturnRows_WhenRunAsReadOnlyUser() {
    User readOnlyUser = TestDataFactory.createUserWithPermissionSet(
      TestDataFactory.READ_ONLY_PERMISSION_SET
    );
    List<BoundaryImpactQueryService.BoundaryMappingRow> rows;

    Test.startTest();
    System.runAs(readOnlyUser) {
      rows = BoundaryImpactQueryService.findBoundaryMappings(
        'Account',
        'Industry'
      );
    }
    Test.stopTest();

    Assert.areEqual(2, rows.size(), 'Read-only users can run impact checks');
  }

  @isTest
  static void shouldThrowQueryException_WhenUserHasNoTrackerAccess() {
    User noAccessUser = TestDataFactory.createUserWithPermissionSet(null);

    Test.startTest();
    System.runAs(noAccessUser) {
      try {
        BoundaryImpactQueryService.findBoundaryMappings('Account', null);
        Assert.fail(
          'Expected a QueryException for a user without object access'
        );
      } catch (QueryException e) {
        Assert.isTrue(
          e.getMessage().length() > 0,
          'User mode query should be rejected'
        );
      }
    }
    Test.stopTest();
  }
}
