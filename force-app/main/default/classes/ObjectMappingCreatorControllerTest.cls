/**
 * Tests for ObjectMappingCreatorController: application picker, edit loading, create and update,
 * duplicate protection and user-mode enforcement.
 */
@isTest
private class ObjectMappingCreatorControllerTest {
  private static final String DUPLICATE_MESSAGE = 'An Object Mapping for this Boundary Application, object, and operation already exists';

  @TestSetup
  static void setupData() {
    Boundary_Application__c application = TestDataFactory.createBoundaryApplication(
      'High',
      true
    );
    TestDataFactory.createBoundaryApplication('Low', true);
    Object_Mapping__c accountMapping = TestDataFactory.createObjectMappings(
      new List<Boundary_Application__c>{ application },
      'Account',
      'Read;Upsert',
      true
    )[0];
    TestDataFactory.createFieldMappings(
      accountMapping,
      new List<String>{ 'Name', 'Industry' },
      false,
      true
    );
  }

  private static Boundary_Application__c highApp() {
    return [
      SELECT Id
      FROM Boundary_Application__c
      WHERE Criticality__c = 'High'
      LIMIT 1
    ];
  }

  private static Object_Mapping__c newMapping(
    String objectApiName,
    String operation
  ) {
    return new Object_Mapping__c(
      Boundary_Application__c = highApp().Id,
      Object_API_Name__c = objectApiName,
      Operation__c = operation,
      Sync_Frequency__c = TestDataFactory.picklistValue(
        Object_Mapping__c.Sync_Frequency__c,
        'Hourly'
      )
    );
  }

  private static String createAndCaptureError(Object_Mapping__c mapping) {
    try {
      ObjectMappingCreatorController.createObjectMapping(mapping);
    } catch (AuraHandledException e) {
      return e.getMessage();
    }
    return null;
  }

  @isTest
  static void shouldReturnApplicationsSortedByName_WhenPickerLoads() {
    List<SchemaDiscoveryService.SchemaOption> options = ObjectMappingCreatorController.getBoundaryApplications();

    Assert.areEqual(2, options.size(), 'Both applications offered');
    Assert.areEqual('Test App High 0', options[0].label, 'Sorted by name');
    Assert.areEqual('Test App Low 0', options[1].label, 'Sorted by name');
    Assert.areEqual(highApp().Id, options[0].value, 'Value is the record Id');
  }

  @isTest
  static void shouldLoadFieldsAndChildren_WhenEditingExistingMapping() {
    Object_Mapping__c existing = [SELECT Id FROM Object_Mapping__c LIMIT 1];

    Test.startTest();
    ObjectMappingCreatorController.ObjectMappingEditData data = ObjectMappingCreatorController.getObjectMappingForEdit(
      existing.Id
    );
    Test.stopTest();

    Assert.areEqual(
      highApp().Id,
      data.boundaryApplicationId,
      'Parent application'
    );
    Assert.areEqual('Account', data.objectApiName, 'Object API name');
    Assert.areEqual('Read;Upsert', data.operation, 'Operation values');
    Assert.areEqual(
      Date.today(),
      data.lastValidatedDate,
      'Last validated date'
    );
    Assert.areEqual(
      new Set<String>{ 'Name', 'Industry' },
      data.fieldMappingIdByFieldApiName.keySet(),
      'Existing field mappings keyed by API name'
    );
  }

  @isTest
  static void shouldThrowAuraHandledException_WhenEditRecordMissing() {
    Object_Mapping__c existing = [SELECT Id FROM Object_Mapping__c LIMIT 1];
    delete existing;

    try {
      ObjectMappingCreatorController.getObjectMappingForEdit(existing.Id);
      Assert.fail('Expected AuraHandledException for a deleted record');
    } catch (AuraHandledException e) {
      Assert.isTrue(
        e.getMessage().contains('could not be found'),
        'Friendly message: ' + e.getMessage()
      );
    }
  }

  @isTest
  static void shouldCreateMapping_WhenNotDuplicate() {
    Test.startTest();
    Id newId = ObjectMappingCreatorController.createObjectMapping(
      newMapping('Contact', 'Read')
    );
    Test.stopTest();

    Object_Mapping__c created = [
      SELECT Object_API_Name__c, Operation__c, Boundary_Application__c
      FROM Object_Mapping__c
      WHERE Id = :newId
    ];
    Assert.areEqual('Contact', created.Object_API_Name__c, 'Object saved');
    Assert.areEqual('Read', created.Operation__c, 'Operation saved');
    Assert.areEqual(
      highApp().Id,
      created.Boundary_Application__c,
      'Parent saved'
    );
  }

  @isTest
  static void shouldBlockCreate_WhenSameAppObjectAndOperationExist() {
    String message = createAndCaptureError(
      newMapping('Account', 'Read;Upsert')
    );

    Assert.isNotNull(message, 'Duplicate should be rejected');
    Assert.isTrue(
      message.startsWith(DUPLICATE_MESSAGE),
      'Duplicate message: ' + message
    );
    Assert.isTrue(
      message.contains('(OM-'),
      'Message names the existing record: ' + message
    );
    Assert.areEqual(
      1,
      [
        SELECT COUNT()
        FROM Object_Mapping__c
        WHERE Object_API_Name__c = 'Account'
      ],
      'No duplicate inserted'
    );
  }

  @isTest
  static void shouldBlockCreate_WhenOperationValuesInDifferentOrder() {
    String message = createAndCaptureError(
      newMapping('Account', 'Upsert;Read')
    );

    Assert.isNotNull(
      message,
      'Same operation set in another order is still a duplicate'
    );
    Assert.isTrue(
      message.startsWith(DUPLICATE_MESSAGE),
      'Duplicate message: ' + message
    );
  }

  @isTest
  static void shouldAllowCreate_WhenOperationDiffers() {
    Id newId = ObjectMappingCreatorController.createObjectMapping(
      newMapping('Account', 'Read')
    );

    Assert.isNotNull(newId, 'Different operation is a separate mapping');
    Assert.areEqual(
      2,
      [
        SELECT COUNT()
        FROM Object_Mapping__c
        WHERE Object_API_Name__c = 'Account'
      ],
      'Both mappings exist'
    );
  }

  @isTest
  static void shouldThrowFriendlyError_WhenRequiredFieldMissing() {
    Object_Mapping__c invalid = newMapping('Contact', null);

    String message = createAndCaptureError(invalid);

    Assert.isNotNull(message, 'Missing Operation should fail');
    Assert.isTrue(
      message.startsWith('Could not save the Object Mapping:'),
      'Friendly prefix: ' + message
    );
    Assert.isFalse(
      message.contains('FIELD_'),
      'No raw status codes in the message: ' + message
    );
  }

  @isTest
  static void shouldUpdateMapping_WhenIdentityUnchanged() {
    Object_Mapping__c existing = [
      SELECT Id, Object_API_Name__c, Operation__c
      FROM Object_Mapping__c
      LIMIT 1
    ];
    existing.Sync_Frequency__c = TestDataFactory.picklistValue(
      Object_Mapping__c.Sync_Frequency__c,
      'Weekly'
    );

    Test.startTest();
    ObjectMappingCreatorController.updateObjectMapping(existing);
    Test.stopTest();

    Object_Mapping__c updated = [
      SELECT Sync_Frequency__c
      FROM Object_Mapping__c
      WHERE Id = :existing.Id
    ];
    Assert.areEqual(
      existing.Sync_Frequency__c,
      updated.Sync_Frequency__c,
      'Record does not flag itself as a duplicate'
    );
  }

  @isTest
  static void shouldBlockUpdate_WhenChangeCreatesDuplicate() {
    Id readId = ObjectMappingCreatorController.createObjectMapping(
      newMapping('Account', 'Read')
    );
    Object_Mapping__c toChange = new Object_Mapping__c(
      Id = readId,
      Object_API_Name__c = 'Account',
      Operation__c = 'Read;Upsert'
    );

    try {
      ObjectMappingCreatorController.updateObjectMapping(toChange);
      Assert.fail('Expected duplicate error');
    } catch (AuraHandledException e) {
      Assert.isTrue(
        e.getMessage().startsWith(DUPLICATE_MESSAGE),
        'Duplicate message: ' + e.getMessage()
      );
    }
    Assert.areEqual(
      'Read',
      [SELECT Operation__c FROM Object_Mapping__c WHERE Id = :readId]
      .Operation__c,
      'Update rolled back'
    );
  }

  @isTest
  static void shouldThrowFriendlyError_WhenUpdateFails() {
    Object_Mapping__c existing = [
      SELECT Id, Object_API_Name__c, Operation__c
      FROM Object_Mapping__c
      LIMIT 1
    ];
    existing.Object_API_Name__c = null;

    try {
      ObjectMappingCreatorController.updateObjectMapping(existing);
      Assert.fail('Expected save error');
    } catch (AuraHandledException e) {
      Assert.isTrue(
        e.getMessage().startsWith('Could not save the Object Mapping:'),
        'Friendly prefix: ' + e.getMessage()
      );
    }
  }

  @isTest
  static void shouldPreventCreate_WhenUserIsReadOnly() {
    User readOnlyUser = TestDataFactory.createUserWithPermissionSet(
      TestDataFactory.READ_ONLY_PERMISSION_SET
    );
    Object_Mapping__c mapping = newMapping('Case', 'Read');
    String message;

    Test.startTest();
    System.runAs(readOnlyUser) {
      message = createAndCaptureError(mapping);
    }
    Test.stopTest();

    Assert.isNotNull(message, 'Read-only users cannot create Object Mappings');
    Assert.isTrue(
      message.startsWith('Could not save the Object Mapping:'),
      'Friendly message: ' + message
    );
    Assert.areEqual(
      0,
      [SELECT COUNT() FROM Object_Mapping__c WHERE Object_API_Name__c = 'Case'],
      'Nothing inserted'
    );
  }

  @isTest
  static void shouldAllowCreate_WhenUserIsAdmin() {
    User adminUser = TestDataFactory.createUserWithPermissionSet(
      TestDataFactory.ADMIN_PERMISSION_SET
    );
    Object_Mapping__c mapping = newMapping('Case', 'Read');
    Id newId;

    Test.startTest();
    System.runAs(adminUser) {
      newId = ObjectMappingCreatorController.createObjectMapping(mapping);
    }
    Test.stopTest();

    Assert.isNotNull(newId, 'Admin permission set can create Object Mappings');
  }
}
