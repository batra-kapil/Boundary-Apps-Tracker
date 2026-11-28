/**
 * Tests for FieldMappingCreatorController: bulk create with duplicate protection, bulk delete and
 * user-mode enforcement.
 */
@isTest
private class FieldMappingCreatorControllerTest {
  private static final String DUPLICATE_MESSAGE = 'These fields are already mapped under this Object Mapping:';

  @TestSetup
  static void setupData() {
    Boundary_Application__c application = TestDataFactory.createBoundaryApplication(
      'High',
      true
    );
    Object_Mapping__c accountMapping = TestDataFactory.createObjectMapping(
      application,
      'Account',
      true
    );
    TestDataFactory.createObjectMapping(application, 'Contact', true);
    TestDataFactory.createFieldMappings(
      accountMapping,
      new List<String>{ 'Name' },
      true,
      true
    );
  }

  private static Object_Mapping__c mappingFor(String objectApiName) {
    return [
      SELECT Id
      FROM Object_Mapping__c
      WHERE Object_API_Name__c = :objectApiName
      LIMIT 1
    ];
  }

  private static String createAndCaptureError(
    List<Field_Mapping__c> fieldMappings
  ) {
    try {
      FieldMappingCreatorController.createFieldMappings(fieldMappings);
    } catch (AuraHandledException e) {
      return e.getMessage();
    }
    return null;
  }

  @isTest
  static void shouldReturnEmptyList_WhenInputNull() {
    Assert.areEqual(
      0,
      FieldMappingCreatorController.createFieldMappings(null).size(),
      'Null input returns empty list'
    );
  }

  @isTest
  static void shouldReturnEmptyList_WhenInputEmpty() {
    Assert.areEqual(
      0,
      FieldMappingCreatorController.createFieldMappings(
          new List<Field_Mapping__c>()
        )
        .size(),
      'Empty input returns empty list'
    );
  }

  @isTest
  static void shouldCreateAllMappings_WhenBulkInput() {
    Object_Mapping__c contactMapping = mappingFor('Contact');
    List<String> fieldApiNames = new List<String>();
    for (Integer i = 0; i < 251; i++) {
      fieldApiNames.add('Custom_Field_' + i + '__c');
    }
    List<Field_Mapping__c> fieldMappings = TestDataFactory.createFieldMappings(
      contactMapping,
      fieldApiNames,
      false,
      false
    );

    Test.startTest();
    List<Id> ids = FieldMappingCreatorController.createFieldMappings(
      fieldMappings
    );
    Test.stopTest();

    Assert.areEqual(251, ids.size(), 'One Id per created mapping');
    Assert.areEqual(
      251,
      [
        SELECT COUNT()
        FROM Field_Mapping__c
        WHERE Object_Mapping__c = :contactMapping.Id AND Is_Critical__c = FALSE
      ],
      'All saved with Is Critical unchecked as sent'
    );
  }

  @isTest
  static void shouldBlockCreate_WhenFieldAlreadyMapped() {
    Object_Mapping__c accountMapping = mappingFor('Account');
    List<Field_Mapping__c> fieldMappings = TestDataFactory.createFieldMappings(
      accountMapping,
      new List<String>{ 'Name', 'Industry' },
      false,
      false
    );

    String message = createAndCaptureError(fieldMappings);

    Assert.isNotNull(message, 'Duplicate should be rejected');
    Assert.isTrue(
      message.startsWith(DUPLICATE_MESSAGE),
      'Duplicate message: ' + message
    );
    Assert.isTrue(
      message.contains('Name (FM-'),
      'Message names the existing record: ' + message
    );
    Assert.areEqual(
      1,
      [
        SELECT COUNT()
        FROM Field_Mapping__c
        WHERE Object_Mapping__c = :accountMapping.Id
      ],
      'Nothing inserted, not even Industry'
    );
  }

  @isTest
  static void shouldBlockCreate_WhenSameFieldRepeatedInInput() {
    Object_Mapping__c contactMapping = mappingFor('Contact');
    List<Field_Mapping__c> fieldMappings = TestDataFactory.createFieldMappings(
      contactMapping,
      new List<String>{ 'Email', 'Email' },
      false,
      false
    );

    String message = createAndCaptureError(fieldMappings);

    Assert.isNotNull(
      message,
      'The same field twice in one request is a duplicate'
    );
    Assert.areEqual(
      0,
      [
        SELECT COUNT()
        FROM Field_Mapping__c
        WHERE Object_Mapping__c = :contactMapping.Id
      ],
      'Nothing inserted'
    );
  }

  @isTest
  static void shouldBlockCreate_WhenDuplicateIsUnderSecondObjectMapping() {
    Object_Mapping__c accountMapping = mappingFor('Account');
    Object_Mapping__c contactMapping = mappingFor('Contact');
    List<Field_Mapping__c> fieldMappings = new List<Field_Mapping__c>();
    fieldMappings.addAll(
      TestDataFactory.createFieldMappings(
        contactMapping,
        new List<String>{ 'Email' },
        false,
        false
      )
    );
    fieldMappings.addAll(
      TestDataFactory.createFieldMappings(
        accountMapping,
        new List<String>{ 'Name' },
        false,
        false
      )
    );

    String message = createAndCaptureError(fieldMappings);

    Assert.isNotNull(
      message,
      'Account.Name is already mapped even though it is not the first record'
    );
    Assert.areEqual(
      1,
      [SELECT COUNT() FROM Field_Mapping__c WHERE Field_API_Name__c = 'Name'],
      'No second Name mapping'
    );
  }

  @isTest
  static void shouldThrowFriendlyError_WhenInsertFails() {
    List<Field_Mapping__c> fieldMappings = new List<Field_Mapping__c>{
      new Field_Mapping__c(Object_Mapping__c = mappingFor('Contact').Id)
    };

    String message = createAndCaptureError(fieldMappings);

    Assert.isNotNull(message, 'Missing Field API Name should fail');
    Assert.isTrue(
      message.startsWith('Could not save the Field Mappings:'),
      'Friendly prefix: ' + message
    );
  }

  @isTest
  static void shouldDeleteMappings_WhenIdsGiven() {
    List<Field_Mapping__c> existing = [SELECT Id FROM Field_Mapping__c];

    Test.startTest();
    FieldMappingCreatorController.deleteFieldMappings(
      new List<Id>{ existing[0].Id }
    );
    Test.stopTest();

    Assert.areEqual(
      0,
      [SELECT COUNT() FROM Field_Mapping__c],
      'Field mapping deleted'
    );
  }

  @isTest
  static void shouldDoNothing_WhenDeleteListEmpty() {
    FieldMappingCreatorController.deleteFieldMappings(new List<Id>());
    FieldMappingCreatorController.deleteFieldMappings(null);

    Assert.areEqual(
      1,
      [SELECT COUNT() FROM Field_Mapping__c],
      'Nothing deleted'
    );
  }

  @isTest
  static void shouldThrowFriendlyError_WhenDeletingMissingRecord() {
    Field_Mapping__c existing = [SELECT Id FROM Field_Mapping__c LIMIT 1];
    delete existing;

    try {
      FieldMappingCreatorController.deleteFieldMappings(
        new List<Id>{ existing.Id }
      );
      Assert.fail('Expected AuraHandledException');
    } catch (AuraHandledException e) {
      Assert.isTrue(
        e.getMessage().startsWith('Could not remove the field mapping(s):'),
        'Friendly prefix: ' + e.getMessage()
      );
    }
  }

  @isTest
  static void shouldPreventCreateAndDelete_WhenUserIsReadOnly() {
    User readOnlyUser = TestDataFactory.createUserWithPermissionSet(
      TestDataFactory.READ_ONLY_PERMISSION_SET
    );
    List<Field_Mapping__c> fieldMappings = TestDataFactory.createFieldMappings(
      mappingFor('Contact'),
      new List<String>{ 'Email' },
      true,
      false
    );
    Id existingId = [SELECT Id FROM Field_Mapping__c LIMIT 1].Id;
    String createMessage;
    String deleteMessage;

    Test.startTest();
    System.runAs(readOnlyUser) {
      createMessage = createAndCaptureError(fieldMappings);
      try {
        FieldMappingCreatorController.deleteFieldMappings(
          new List<Id>{ existingId }
        );
      } catch (AuraHandledException e) {
        deleteMessage = e.getMessage();
      }
    }
    Test.stopTest();

    Assert.isNotNull(
      createMessage,
      'Read-only users cannot create Field Mappings'
    );
    Assert.isNotNull(
      deleteMessage,
      'Read-only users cannot delete Field Mappings'
    );
    Assert.areEqual(
      1,
      [SELECT COUNT() FROM Field_Mapping__c],
      'Nothing created or deleted'
    );
  }
}
