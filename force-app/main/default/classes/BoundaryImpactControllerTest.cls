/**
 * Tests for BoundaryImpactController, the @AuraEnabled controller behind the impact panel,
 * network graph and dashboard.
 */
@isTest
private class BoundaryImpactControllerTest {
  private static final String HIGH_APP = 'Test App High 0';

  @TestSetup
  static void setupData() {
    Boundary_Application__c highApp = TestDataFactory.createBoundaryApplication(
      'High',
      true
    );
    Boundary_Application__c lowApp = TestDataFactory.createBoundaryApplication(
      'Low',
      true
    );
    Object_Mapping__c highContact = TestDataFactory.createObjectMapping(
      highApp,
      'Contact',
      true
    );
    TestDataFactory.createObjectMapping(lowApp, 'Contact', true);
    TestDataFactory.createObjectMapping(lowApp, 'Account', true);
    TestDataFactory.createFieldMappings(
      highContact,
      new List<String>{ 'Email' },
      true,
      true
    );
  }

  @isTest
  static void shouldReturnApplications_WhenObjectTracked() {
    Test.startTest();
    BoundaryImpactController.BoundaryImpactSummary summary = BoundaryImpactController.getBoundaryImpact(
      'Contact',
      null
    );
    Test.stopTest();

    Assert.areEqual('Contact', summary.objectApiName, 'Echoes object');
    Assert.isNull(summary.fieldApiName, 'No field requested');
    Assert.isTrue(summary.hasKnownBoundaryApplications, 'Contact is tracked');
    Assert.areEqual(
      2,
      summary.applications.size(),
      'Two applications map Contact'
    );
  }

  @isTest
  static void shouldReturnFieldDetail_WhenFieldTracked() {
    BoundaryImpactController.BoundaryImpactSummary summary = BoundaryImpactController.getBoundaryImpact(
      'Contact',
      'Email'
    );

    Assert.areEqual(
      1,
      summary.applications.size(),
      'Only the High app maps Contact.Email'
    );
    BoundaryImpactController.BoundaryApplicationView view = summary.applications[0];
    Assert.areEqual(HIGH_APP, view.applicationName, 'High app');
    Assert.isNotNull(view.applicationId, 'Application Id for navigation');
    Assert.areEqual('High', view.criticality, 'Criticality');
    Assert.areEqual(true, view.isCriticalField, 'Email is critical');
    Assert.areEqual(
      'ext_Email',
      view.externalSystemFieldName,
      'External field name'
    );
    Assert.areEqual(
      UserInfo.getName(),
      view.technicalOwnerName,
      'Technical owner'
    );
    Assert.areEqual(
      'https://example.com/docs/0',
      view.documentationLink,
      'Documentation link'
    );
  }

  @isTest
  static void shouldReturnNoApplications_WhenObjectNotTracked() {
    BoundaryImpactController.BoundaryImpactSummary summary = BoundaryImpactController.getBoundaryImpact(
      'Case',
      null
    );

    Assert.isFalse(summary.hasKnownBoundaryApplications, 'Case is not tracked');
    Assert.areEqual(0, summary.applications.size(), 'Empty list, never null');
  }

  @isTest
  static void shouldReturnDistinctSortedObjects_WhenMappingsExist() {
    List<String> objectApiNames = BoundaryImpactController.getTrackedObjectApiNames();

    Assert.areEqual(
      new List<String>{ 'Account', 'Contact' },
      objectApiNames,
      'Distinct and alphabetical'
    );
  }

  @isTest
  static void shouldReturnEmptyObjectList_WhenNoMappings() {
    delete [SELECT Id FROM Object_Mapping__c];

    Assert.areEqual(
      0,
      BoundaryImpactController.getTrackedObjectApiNames().size(),
      'No tracked objects'
    );
  }

  @isTest
  static void shouldThrowAuraHandledException_WhenImpactUserHasNoAccess() {
    User noAccessUser = TestDataFactory.createUserWithPermissionSet(null);

    Test.startTest();
    System.runAs(noAccessUser) {
      try {
        BoundaryImpactController.getBoundaryImpact('Contact', null);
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

  @isTest
  static void shouldThrowAuraHandledException_WhenObjectListUserHasNoAccess() {
    User noAccessUser = TestDataFactory.createUserWithPermissionSet(null);

    Test.startTest();
    System.runAs(noAccessUser) {
      try {
        BoundaryImpactController.getTrackedObjectApiNames();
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
