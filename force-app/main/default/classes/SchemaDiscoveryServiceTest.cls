/**
 * Tests for SchemaDiscoveryService, the read-only describe lookups behind the object and field
 * pickers.
 */
@isTest
private class SchemaDiscoveryServiceTest {
  private static Set<String> valuesOf(
    List<SchemaDiscoveryService.SchemaOption> options
  ) {
    Set<String> values = new Set<String>();
    for (SchemaDiscoveryService.SchemaOption option : options) {
      values.add(option.value);
    }
    return values;
  }

  private static void assertSortedByLabel(
    List<SchemaDiscoveryService.SchemaOption> options
  ) {
    for (Integer i = 1; i < options.size(); i++) {
      String previous = options[i - 1].label.toLowerCase();
      String current = options[i].label.toLowerCase();
      Assert.isTrue(
        previous <= current,
        'Options sorted by label: ' + previous + ' before ' + current
      );
    }
  }

  @isTest
  static void shouldIncludeStandardAndTrackerObjects_WhenListingObjects() {
    Test.startTest();
    List<SchemaDiscoveryService.SchemaOption> options = SchemaDiscoveryService.getTrackableObjects();
    Test.stopTest();

    Set<String> values = valuesOf(options);
    Assert.isTrue(values.contains('Account'), 'Account is trackable');
    Assert.isTrue(
      values.contains('Boundary_Application__c'),
      'Custom objects are trackable'
    );
    assertSortedByLabel(options);
  }

  @isTest
  static void shouldReturnAccessibleFieldsWithLabels_WhenObjectValid() {
    List<SchemaDiscoveryService.SchemaOption> options = SchemaDiscoveryService.getFieldsForObject(
      'Account'
    );

    Set<String> values = valuesOf(options);
    Assert.isTrue(values.contains('Name'), 'Account.Name offered');
    Assert.isTrue(values.contains('Industry'), 'Account.Industry offered');
    for (SchemaDiscoveryService.SchemaOption option : options) {
      if (option.value == 'Industry') {
        Assert.areEqual(
          Account.Industry.getDescribe().getLabel(),
          option.label,
          'Label comes from the describe'
        );
      }
    }
    assertSortedByLabel(options);
  }

  @isTest
  static void shouldThrowAuraHandledException_WhenObjectBlank() {
    try {
      SchemaDiscoveryService.getFieldsForObject('');
      Assert.fail('Expected AuraHandledException');
    } catch (AuraHandledException e) {
      Assert.areEqual(
        'An object API name is required to look up its fields.',
        e.getMessage(),
        'Blank object message'
      );
    }
  }

  @isTest
  static void shouldThrowAuraHandledException_WhenObjectUnknown() {
    try {
      SchemaDiscoveryService.getFieldsForObject('Not_A_Real_Object__c');
      Assert.fail('Expected AuraHandledException');
    } catch (AuraHandledException e) {
      Assert.areEqual(
        '"Not_A_Real_Object__c" is not a recognized Salesforce object.',
        e.getMessage(),
        'Unknown object message'
      );
    }
  }

  @isTest
  static void shouldThrowAuraHandledException_WhenUserCannotAccessObject() {
    User noAccessUser = TestDataFactory.createUserWithPermissionSet(null);

    Test.startTest();
    System.runAs(noAccessUser) {
      try {
        SchemaDiscoveryService.getFieldsForObject('Boundary_Application__c');
        Assert.fail('Expected AuraHandledException');
      } catch (AuraHandledException e) {
        Assert.areEqual(
          'You do not have access to "Boundary_Application__c".',
          e.getMessage(),
          'No access message'
        );
      }
    }
    Test.stopTest();
  }

  @isTest
  static void shouldExcludeInaccessibleObjects_WhenUserHasNoTrackerAccess() {
    User noAccessUser = TestDataFactory.createUserWithPermissionSet(null);
    List<SchemaDiscoveryService.SchemaOption> options;

    Test.startTest();
    System.runAs(noAccessUser) {
      options = SchemaDiscoveryService.getTrackableObjects();
    }
    Test.stopTest();

    Assert.isFalse(
      valuesOf(options).contains('Boundary_Application__c'),
      'Objects the user cannot read are hidden'
    );
  }

  @isTest
  static void shouldCompareLabelsIgnoringCaseAndNulls_WhenSorting() {
    SchemaDiscoveryService.SchemaOption alpha = new SchemaDiscoveryService.SchemaOption();
    alpha.label = 'alpha';
    SchemaDiscoveryService.SchemaOption upperAlpha = new SchemaDiscoveryService.SchemaOption();
    upperAlpha.label = 'ALPHA';
    SchemaDiscoveryService.SchemaOption beta = new SchemaDiscoveryService.SchemaOption();
    beta.label = 'Beta';
    SchemaDiscoveryService.SchemaOption blank = new SchemaDiscoveryService.SchemaOption();

    Assert.areEqual(
      0,
      alpha.compareTo(upperAlpha),
      'Case-insensitive equality'
    );
    Assert.areEqual(-1, alpha.compareTo(beta), 'alpha before Beta');
    Assert.areEqual(1, beta.compareTo(alpha), 'Beta after alpha');
    Assert.areEqual(-1, blank.compareTo(alpha), 'Null label sorts first');
  }

  @isTest
  static void shouldFallBackToApiName_WhenLabelMissingOrPlaceholder() {
    Assert.areEqual(
      'Legacy__c',
      SchemaDiscoveryService.sanitizeLabel(null, 'Legacy__c'),
      'Null label'
    );
    Assert.areEqual(
      'Legacy__c',
      SchemaDiscoveryService.sanitizeLabel('  ', 'Legacy__c'),
      'Blank label'
    );
    Assert.areEqual(
      'Legacy__c',
      SchemaDiscoveryService.sanitizeLabel(
        '__MISSING LABEL__ PropertyFile',
        'Legacy__c'
      ),
      'Placeholder label'
    );
    Assert.areEqual(
      'Legacy Id',
      SchemaDiscoveryService.sanitizeLabel('Legacy Id', 'Legacy__c'),
      'Real label kept'
    );
  }
}
