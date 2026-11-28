/**
 * Tests for BoundarySearchController and BoundaryImpactQueryService.searchDependencies.
 *
 * Data set:
 *   High / Active app   -> Account mapping: Name (critical), Industry (not), Legacy_Id__c (critical)
 *                       -> Contact mapping: no Field Mappings
 *   Low / Deprecated app -> Account mapping: Industry (critical), LegacyXId__c (not)
 */
@isTest
private class BoundarySearchControllerTest {
  private static final String HIGH_APP = 'Test App High 0';
  private static final String LOW_APP = 'Test App Low 0';

  @TestSetup
  static void setupData() {
    Boundary_Application__c highApp = TestDataFactory.createBoundaryApplication(
      'High',
      true
    );
    Boundary_Application__c lowApp = TestDataFactory.createBoundaryApplication(
      'Low',
      false
    );
    lowApp.Status__c = TestDataFactory.picklistValue(
      Boundary_Application__c.Status__c,
      'Deprecated'
    );
    insert lowApp;

    Object_Mapping__c highAccount = TestDataFactory.createObjectMapping(
      highApp,
      'Account',
      true
    );
    TestDataFactory.createObjectMapping(highApp, 'Contact', true);
    Object_Mapping__c lowAccount = TestDataFactory.createObjectMapping(
      lowApp,
      'Account',
      true
    );

    TestDataFactory.createFieldMappings(
      highAccount,
      new List<String>{ 'Name', 'Legacy_Id__c' },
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
      lowAccount,
      new List<String>{ 'Industry' },
      true,
      true
    );
    TestDataFactory.createFieldMappings(
      lowAccount,
      new List<String>{ 'LegacyXId__c' },
      false,
      true
    );
  }

  private static BoundarySearchController.SearchResponse search(
    String objectName,
    String fieldName
  ) {
    return BoundarySearchController.searchDependencies(
      objectName,
      fieldName,
      null,
      null,
      false
    );
  }

  private static List<String> keys(
    BoundarySearchController.SearchResponse response
  ) {
    List<String> values = new List<String>();
    for (BoundarySearchController.SearchRow row : response.rows) {
      values.add(
        row.applicationName + '|' + row.objectApiName + '|' + row.fieldApiName
      );
    }
    return values;
  }

  @isTest
  static void shouldMatchPartialObjectIgnoringCase_WhenObjectOnly() {
    Test.startTest();
    BoundarySearchController.SearchResponse response = search('acc', null);
    Test.stopTest();

    Assert.areEqual(
      new List<String>{
        HIGH_APP + '|Account|Legacy_Id__c',
        HIGH_APP + '|Account|Name',
        LOW_APP + '|Account|Industry',
        HIGH_APP + '|Account|Industry',
        LOW_APP + '|Account|LegacyXId__c'
      },
      keys(response),
      'Critical first, then application, then field'
    );
    Assert.isFalse(response.limitReached, 'Under the limit');
    Assert.areEqual(
      BoundaryImpactQueryService.SEARCH_ROW_LIMIT,
      response.rowLimit,
      'Limit reported'
    );
  }

  @isTest
  static void shouldIncludeObjectMappingWithoutFields_WhenNoFieldFilter() {
    BoundarySearchController.SearchResponse response = search('Contact', '');

    Assert.areEqual(
      1,
      response.rows.size(),
      'Contact mapping has no fields but is still a dependency'
    );
    BoundarySearchController.SearchRow row = response.rows[0];
    Assert.areEqual(HIGH_APP, row.applicationName, 'Application');
    Assert.isNull(row.fieldApiName, 'No field recorded');
    Assert.isNull(row.fieldMappingId, 'No Field Mapping');
    Assert.areEqual(
      row.objectMappingId,
      row.rowKey,
      'Row key falls back to the Object Mapping Id'
    );
  }

  @isTest
  static void shouldReturnFieldRowsWithDetails_WhenObjectAndField() {
    BoundarySearchController.SearchResponse response = search(
      'Account',
      'industry'
    );

    Assert.areEqual(
      new List<String>{
        LOW_APP + '|Account|Industry',
        HIGH_APP + '|Account|Industry'
      },
      keys(response),
      'Critical first'
    );
    BoundarySearchController.SearchRow row = response.rows[0];
    Assert.isTrue(row.isCritical, 'Is Critical copied');
    Assert.areEqual('Low', row.criticality, 'Application criticality');
    Assert.areEqual('Deprecated', row.status, 'Application status');
    Assert.areEqual('Read', row.operation, 'Operation');
    Assert.areEqual(
      row.fieldMappingId,
      row.rowKey,
      'Row key is the Field Mapping Id'
    );
    Assert.isNotNull(row.applicationId, 'Application Id for the link');
  }

  @isTest
  static void shouldReturnNothing_WhenNoRecordedDependency() {
    Assert.areEqual(
      0,
      search('Opportunity', null).rows.size(),
      'Opportunity is not tracked'
    );
    Assert.areEqual(
      0,
      search('Account', 'Phone').rows.size(),
      'Account.Phone is not tracked'
    );
  }

  @isTest
  static void shouldTreatUnderscoreLiterally_WhenInputContainsUnderscore() {
    BoundarySearchController.SearchResponse response = search(null, 'y_I');

    Assert.areEqual(
      new List<String>{ HIGH_APP + '|Account|Legacy_Id__c' },
      keys(response),
      'An unescaped _ would also match LegacyXId__c'
    );
  }

  @isTest
  static void shouldTreatPercentLiterally_WhenInputContainsPercent() {
    Assert.areEqual(
      0,
      search('%', null).rows.size(),
      'An unescaped % would match every object'
    );
    Assert.areEqual(
      0,
      search(null, '100%_').rows.size(),
      'Mixed wildcards are literal'
    );
  }

  @isTest
  static void shouldTreatBackslashLiterally_WhenInputContainsBackslash() {
    Assert.areEqual(
      0,
      search('Acc\\ount', null).rows.size(),
      'Backslash is escaped, not an error'
    );
  }

  @isTest
  static void shouldReturnEverything_WhenNoTermsOrFilters() {
    Assert.areEqual(
      6,
      search(null, null).rows.size(),
      'Five Field Mappings plus the Contact mapping without fields'
    );
  }

  @isTest
  static void shouldFilterByApplicationCriticality_WhenCriticalitySet() {
    BoundarySearchController.SearchResponse response = BoundarySearchController.searchDependencies(
      null,
      null,
      'High',
      null,
      false
    );

    Assert.areEqual(
      4,
      response.rows.size(),
      'Three High app Field Mappings plus its Contact mapping'
    );
    for (BoundarySearchController.SearchRow row : response.rows) {
      Assert.areEqual(HIGH_APP, row.applicationName, 'Only the High app');
    }
  }

  @isTest
  static void shouldFilterByApplicationStatus_WhenStatusSet() {
    BoundarySearchController.SearchResponse response = BoundarySearchController.searchDependencies(
      'Account',
      null,
      null,
      'Deprecated',
      false
    );

    Assert.areEqual(
      new List<String>{
        LOW_APP + '|Account|Industry',
        LOW_APP + '|Account|LegacyXId__c'
      },
      keys(response),
      'Only the Deprecated app'
    );
  }

  @isTest
  static void shouldReturnOnlyCriticalFields_WhenCriticalOnly() {
    BoundarySearchController.SearchResponse response = BoundarySearchController.searchDependencies(
      null,
      null,
      null,
      null,
      true
    );

    Assert.areEqual(
      3,
      response.rows.size(),
      'Three critical Field Mappings, no object-only rows'
    );
    for (BoundarySearchController.SearchRow row : response.rows) {
      Assert.isTrue(row.isCritical, 'Only critical rows');
    }
  }

  @isTest
  static void shouldThrowAuraHandledException_WhenCriticalityInvalid() {
    try {
      BoundarySearchController.searchDependencies(
        'Account',
        null,
        'Extreme',
        null,
        false
      );
      Assert.fail('Expected AuraHandledException');
    } catch (AuraHandledException e) {
      Assert.areEqual(
        '"Extreme" is not a valid Criticality value.',
        e.getMessage(),
        'Filter values are allowlisted'
      );
    }
  }

  @isTest
  static void shouldThrowAuraHandledException_WhenStatusInvalid() {
    try {
      BoundarySearchController.searchDependencies(
        'Account',
        null,
        null,
        'Retired',
        false
      );
      Assert.fail('Expected AuraHandledException');
    } catch (AuraHandledException e) {
      Assert.areEqual(
        '"Retired" is not a valid Status value.',
        e.getMessage(),
        'Filter values are allowlisted'
      );
    }
  }

  @isTest
  static void shouldCapRowsAndFlagLimit_WhenMoreThanLimitMatch() {
    Object_Mapping__c contactMapping = [
      SELECT Id
      FROM Object_Mapping__c
      WHERE Object_API_Name__c = 'Contact'
    ];
    List<String> fieldApiNames = new List<String>();
    for (Integer i = 0; i < BoundaryImpactQueryService.SEARCH_ROW_LIMIT; i++) {
      fieldApiNames.add('Bulk_Field_' + i + '__c');
    }
    TestDataFactory.createFieldMappings(
      contactMapping,
      fieldApiNames,
      false,
      true
    );

    Test.startTest();
    BoundarySearchController.SearchResponse response = search(null, null);
    Test.stopTest();

    Assert.areEqual(
      BoundaryImpactQueryService.SEARCH_ROW_LIMIT,
      response.rows.size(),
      'Rows capped'
    );
    Assert.isTrue(response.limitReached, 'Limit flagged');
    Assert.isTrue(response.rows[0].isCritical, 'Critical rows survive the cap');
  }

  @isTest
  static void shouldFlagLimit_WhenObjectOnlyRowsPushPastLimit() {
    Object_Mapping__c highAccount = [
      SELECT Id
      FROM Object_Mapping__c
      WHERE
        Object_API_Name__c = 'Account'
        AND Boundary_Application__r.Criticality__c = 'High'
    ];
    List<String> fieldApiNames = new List<String>();
    for (
      Integer i = 0; i < BoundaryImpactQueryService.SEARCH_ROW_LIMIT - 5; i++
    ) {
      fieldApiNames.add('Bulk_Field_' + i + '__c');
    }
    TestDataFactory.createFieldMappings(
      highAccount,
      fieldApiNames,
      false,
      true
    );

    BoundarySearchController.SearchResponse response = search(null, null);

    Assert.areEqual(
      BoundaryImpactQueryService.SEARCH_ROW_LIMIT,
      response.rows.size(),
      '500 Field Mapping rows; the Contact row is cut'
    );
    Assert.isTrue(response.limitReached, 'Limit flagged across both queries');
  }

  @isTest
  static void shouldReturnEmptyResult_WhenCriteriaNull() {
    BoundaryImpactQueryService.SearchResult result = BoundaryImpactQueryService.searchDependencies(
      null
    );

    Assert.areEqual(0, result.rows.size(), 'Null criteria returns nothing');
    Assert.areEqual(
      BoundaryImpactQueryService.SEARCH_ROW_LIMIT,
      result.rowLimit,
      'Limit still reported'
    );
  }

  @isTest
  static void shouldEscapeWildcardsAndTrim_WhenBuildingLikePattern() {
    Assert.areEqual(
      '%',
      BoundaryImpactQueryService.toLikePattern(null),
      'Null matches everything'
    );
    Assert.areEqual(
      '%',
      BoundaryImpactQueryService.toLikePattern('   '),
      'Blank matches everything'
    );
    Assert.areEqual(
      '%Account%',
      BoundaryImpactQueryService.toLikePattern('  Account '),
      'Trimmed contains pattern'
    );
    Assert.areEqual(
      '%a\\%b\\_c\\\\d%',
      BoundaryImpactQueryService.toLikePattern('a%b_c\\d'),
      'Wildcards and backslash escaped'
    );
  }

  @isTest
  static void shouldReturnRows_WhenRunAsReadOnlyUser() {
    User readOnlyUser = TestDataFactory.createUserWithPermissionSet(
      TestDataFactory.READ_ONLY_PERMISSION_SET
    );
    BoundarySearchController.SearchResponse response;

    Test.startTest();
    System.runAs(readOnlyUser) {
      response = search('Account', 'Industry');
    }
    Test.stopTest();

    Assert.areEqual(2, response.rows.size(), 'Read-only users can search');
  }

  @isTest
  static void shouldThrowAuraHandledException_WhenUserHasNoAccess() {
    User noAccessUser = TestDataFactory.createUserWithPermissionSet(null);

    Test.startTest();
    System.runAs(noAccessUser) {
      try {
        search('Account', null);
        Assert.fail('Expected AuraHandledException');
      } catch (AuraHandledException e) {
        Assert.isTrue(
          e.getMessage().contains('permission'),
          'Friendly message: ' + e.getMessage()
        );
      }
    }
    Test.stopTest();
  }
}
