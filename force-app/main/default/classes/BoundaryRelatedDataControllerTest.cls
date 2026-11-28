/**
 * Tests for BoundaryRelatedDataController.getRelatedFieldMappings.
 *
 * Data set: one application with an Account mapping (Name critical, Industry not critical) and
 * a Contact mapping (Email critical), plus a second application with its own Case mapping.
 */
@isTest
private class BoundaryRelatedDataControllerTest {
  @TestSetup
  static void setupData() {
    Boundary_Application__c application = TestDataFactory.createBoundaryApplication(
      'High',
      true
    );
    Boundary_Application__c otherApplication = TestDataFactory.createBoundaryApplication(
      'Low',
      true
    );
    Object_Mapping__c accountMapping = TestDataFactory.createObjectMapping(
      application,
      'Account',
      true
    );
    Object_Mapping__c contactMapping = TestDataFactory.createObjectMapping(
      application,
      'Contact',
      true
    );
    Object_Mapping__c caseMapping = TestDataFactory.createObjectMapping(
      otherApplication,
      'Case',
      true
    );
    TestDataFactory.createFieldMappings(
      accountMapping,
      new List<String>{ 'Name' },
      true,
      true
    );
    TestDataFactory.createFieldMappings(
      accountMapping,
      new List<String>{ 'Industry' },
      false,
      true
    );
    TestDataFactory.createFieldMappings(
      contactMapping,
      new List<String>{ 'Email' },
      true,
      true
    );
    TestDataFactory.createFieldMappings(
      caseMapping,
      new List<String>{ 'Subject' },
      true,
      true
    );
  }

  private static List<String> keys(
    List<BoundaryRelatedDataController.FieldMappingRow> rows
  ) {
    List<String> values = new List<String>();
    for (BoundaryRelatedDataController.FieldMappingRow row : rows) {
      values.add(row.objectApiName + '.' + row.fieldApiName);
    }
    return values;
  }

  @isTest
  static void shouldReturnAllGrandchildrenCriticalFirst_WhenApplicationRecord() {
    Id applicationId = [
      SELECT Id
      FROM Boundary_Application__c
      WHERE Criticality__c = 'High'
    ]
    .Id;

    Test.startTest();
    BoundaryRelatedDataController.RelatedFieldMappings result = BoundaryRelatedDataController.getRelatedFieldMappings(
      applicationId
    );
    Test.stopTest();

    Assert.areEqual('application', result.scope, 'Scope');
    Assert.areEqual(
      new List<String>{ 'Account.Name', 'Contact.Email', 'Account.Industry' },
      keys(result.rows),
      'Critical first, then object, then field; other applications excluded'
    );
    Assert.isFalse(result.limitReached, 'Well under the limit');
    Assert.areEqual(
      BoundaryRelatedDataController.ROW_LIMIT,
      result.rowLimit,
      'Limit reported'
    );
    BoundaryRelatedDataController.FieldMappingRow first = result.rows[0];
    Assert.isTrue(first.isCritical, 'Is Critical copied');
    Assert.areEqual(
      'Read',
      first.operation,
      'Operation copied from the Object Mapping'
    );
    Assert.isNotNull(first.objectMappingId, 'Object Mapping Id for the link');
    Assert.isTrue(
      first.objectMappingName.startsWith('OM-'),
      'Object Mapping name'
    );
    Assert.isTrue(first.name.startsWith('FM-'), 'Field Mapping name');
    Assert.areEqual(
      'ext_Name',
      first.externalSystemFieldName,
      'External field name'
    );
  }

  @isTest
  static void shouldReturnChildren_WhenObjectMappingRecord() {
    Id accountMappingId = [
      SELECT Id
      FROM Object_Mapping__c
      WHERE Object_API_Name__c = 'Account'
    ]
    .Id;

    BoundaryRelatedDataController.RelatedFieldMappings result = BoundaryRelatedDataController.getRelatedFieldMappings(
      accountMappingId
    );

    Assert.areEqual('objectMapping', result.scope, 'Scope');
    Assert.areEqual(
      new List<String>{ 'Account.Name', 'Account.Industry' },
      keys(result.rows),
      'Only this mapping'
    );
  }

  @isTest
  static void shouldReturnSiblingsExcludingSelf_WhenFieldMappingRecord() {
    Id nameMappingId = [
      SELECT Id
      FROM Field_Mapping__c
      WHERE Field_API_Name__c = 'Name'
    ]
    .Id;

    BoundaryRelatedDataController.RelatedFieldMappings result = BoundaryRelatedDataController.getRelatedFieldMappings(
      nameMappingId
    );

    Assert.areEqual('siblings', result.scope, 'Scope');
    Assert.areEqual(
      new List<String>{ 'Account.Industry' },
      keys(result.rows),
      'Sibling only, never the record itself'
    );
  }

  @isTest
  static void shouldReturnEmpty_WhenFieldMappingHasNoSiblings() {
    Id emailMappingId = [
      SELECT Id
      FROM Field_Mapping__c
      WHERE Field_API_Name__c = 'Email'
    ]
    .Id;

    BoundaryRelatedDataController.RelatedFieldMappings result = BoundaryRelatedDataController.getRelatedFieldMappings(
      emailMappingId
    );

    Assert.areEqual(
      0,
      result.rows.size(),
      'Email is the only field under the Contact mapping'
    );
  }

  @isTest
  static void shouldReturnEmpty_WhenFieldMappingDeleted() {
    Field_Mapping__c emailMapping = [
      SELECT Id
      FROM Field_Mapping__c
      WHERE Field_API_Name__c = 'Email'
    ];
    delete emailMapping;

    BoundaryRelatedDataController.RelatedFieldMappings result = BoundaryRelatedDataController.getRelatedFieldMappings(
      emailMapping.Id
    );

    Assert.areEqual(
      0,
      result.rows.size(),
      'Deleted record has no siblings to show'
    );
  }

  @isTest
  static void shouldCapRowsAtLimit_WhenMoreMappingsExist() {
    Object_Mapping__c caseMapping = [
      SELECT Id, Boundary_Application__c
      FROM Object_Mapping__c
      WHERE Object_API_Name__c = 'Case'
    ];
    List<String> fieldApiNames = new List<String>();
    for (Integer i = 0; i < BoundaryRelatedDataController.ROW_LIMIT; i++) {
      fieldApiNames.add('Bulk_Field_' + i + '__c');
    }
    TestDataFactory.createFieldMappings(
      caseMapping,
      fieldApiNames,
      false,
      true
    );

    Test.startTest();
    BoundaryRelatedDataController.RelatedFieldMappings result = BoundaryRelatedDataController.getRelatedFieldMappings(
      caseMapping.Boundary_Application__c
    );
    Test.stopTest();

    Assert.areEqual(
      BoundaryRelatedDataController.ROW_LIMIT,
      result.rows.size(),
      'Rows capped at the limit'
    );
    Assert.isTrue(result.limitReached, 'Limit flagged');
    Assert.areEqual(
      'Case.Subject',
      keys(result.rows)[0],
      'Critical Subject still sorts first'
    );
  }

  @isTest
  static void shouldThrowAuraHandledException_WhenRecordIdNull() {
    try {
      BoundaryRelatedDataController.getRelatedFieldMappings(null);
      Assert.fail('Expected AuraHandledException');
    } catch (AuraHandledException e) {
      Assert.areEqual(
        'A record Id is required.',
        e.getMessage(),
        'Null Id message'
      );
    }
  }

  @isTest
  static void shouldThrowAuraHandledException_WhenUnsupportedObject() {
    try {
      BoundaryRelatedDataController.getRelatedFieldMappings(
        UserInfo.getUserId()
      );
      Assert.fail('Expected AuraHandledException');
    } catch (AuraHandledException e) {
      Assert.isTrue(
        e.getMessage().startsWith('Related Field Mappings are only available'),
        'Unsupported object message'
      );
    }
  }

  @isTest
  static void shouldReturnRows_WhenRunAsReadOnlyUser() {
    User readOnlyUser = TestDataFactory.createUserWithPermissionSet(
      TestDataFactory.READ_ONLY_PERMISSION_SET
    );
    Id applicationId = [
      SELECT Id
      FROM Boundary_Application__c
      WHERE Criticality__c = 'High'
    ]
    .Id;
    BoundaryRelatedDataController.RelatedFieldMappings result;

    Test.startTest();
    System.runAs(readOnlyUser) {
      result = BoundaryRelatedDataController.getRelatedFieldMappings(
        applicationId
      );
    }
    Test.stopTest();

    Assert.areEqual(
      3,
      result.rows.size(),
      'Read-only users see the same chain'
    );
  }

  @isTest
  static void shouldThrowAuraHandledException_WhenUserHasNoAccess() {
    User noAccessUser = TestDataFactory.createUserWithPermissionSet(null);
    Id applicationId = [
      SELECT Id
      FROM Boundary_Application__c
      WHERE Criticality__c = 'High'
    ]
    .Id;

    Test.startTest();
    System.runAs(noAccessUser) {
      try {
        BoundaryRelatedDataController.getRelatedFieldMappings(applicationId);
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
