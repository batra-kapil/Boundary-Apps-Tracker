/**
 * Write-side controller for Field_Mapping__c records, called from objectMappingCreator's field
 * multi-select — both on initial create (bulk-create one Field Mapping per selected field) and
 * on edit (bulk-create newly-added fields, bulk-delete deselected ones). There's no standalone
 * one-at-a-time "New Field Mapping" screen anymore, since mapping fields individually didn't
 * scale for objects with many fields.
 */
public with sharing class FieldMappingCreatorController {
  @AuraEnabled
  public static List<Id> createFieldMappings(
    List<Field_Mapping__c> fieldMappings
  ) {
    if (fieldMappings == null || fieldMappings.isEmpty()) {
      return new List<Id>();
    }

    assertNoRepeatedFields(fieldMappings);
    assertNoExistingFields(fieldMappings);

    try {
      Database.insert(fieldMappings, AccessLevel.USER_MODE);
    } catch (DmlException e) {
      throw friendlyError(
        'Could not save the Field Mappings: ' + e.getDmlMessage(0)
      );
    } catch (Exception e) {
      throw friendlyError(
        'Could not save the Field Mappings: you may not have permission to create Field Mappings.'
      );
    }

    List<Id> ids = new List<Id>();
    for (Field_Mapping__c fieldMapping : fieldMappings) {
      ids.add(fieldMapping.Id);
    }
    return ids;
  }

  @AuraEnabled
  public static void deleteFieldMappings(List<Id> fieldMappingIds) {
    if (fieldMappingIds == null || fieldMappingIds.isEmpty()) {
      return;
    }
    try {
      Database.delete(fieldMappingIds, AccessLevel.USER_MODE);
    } catch (DmlException e) {
      throw friendlyError(
        'Could not remove the field mapping(s): ' + e.getDmlMessage(0)
      );
    } catch (Exception e) {
      throw friendlyError(
        'Could not remove the field mapping(s): you may not have permission to delete Field Mappings.'
      );
    }
  }

  // Field API names are case-insensitive in Salesforce, so the duplicate key ignores case.
  private static String duplicateKey(Id objectMappingId, String fieldApiName) {
    return objectMappingId +
      '|' +
      (fieldApiName == null ? '' : fieldApiName.toLowerCase());
  }

  // The same field listed twice in one request would otherwise insert two identical mappings,
  // because the existing-record check below only sees what is already saved.
  private static void assertNoRepeatedFields(
    List<Field_Mapping__c> fieldMappings
  ) {
    Set<String> seenKeys = new Set<String>();
    List<String> repeatedFields = new List<String>();
    for (Field_Mapping__c fieldMapping : fieldMappings) {
      String key = duplicateKey(
        fieldMapping.Object_Mapping__c,
        fieldMapping.Field_API_Name__c
      );
      if (!seenKeys.add(key)) {
        repeatedFields.add(fieldMapping.Field_API_Name__c);
      }
    }
    if (!repeatedFields.isEmpty()) {
      throw friendlyError(
        'These fields were selected more than once: ' +
          String.join(repeatedFields, ', ') +
          '.'
      );
    }
  }

  // A given field shouldn't be mapped twice under the same Object Mapping. Checked in bulk up
  // front, one query for the whole batch, across every Object Mapping in the request (earlier
  // versions only checked the first record's Object Mapping).
  private static void assertNoExistingFields(
    List<Field_Mapping__c> fieldMappings
  ) {
    Set<Id> objectMappingIds = new Set<Id>();
    Set<String> fieldApiNames = new Set<String>();
    Set<String> requestedKeys = new Set<String>();
    for (Field_Mapping__c fieldMapping : fieldMappings) {
      objectMappingIds.add(fieldMapping.Object_Mapping__c);
      fieldApiNames.add(fieldMapping.Field_API_Name__c);
      requestedKeys.add(
        duplicateKey(
          fieldMapping.Object_Mapping__c,
          fieldMapping.Field_API_Name__c
        )
      );
    }

    List<String> duplicateDescriptions = new List<String>();
    for (Field_Mapping__c existing : [
      SELECT Id, Name, Object_Mapping__c, Field_API_Name__c
      FROM Field_Mapping__c
      WHERE
        Object_Mapping__c IN :objectMappingIds
        AND Field_API_Name__c IN :fieldApiNames
      WITH USER_MODE
      ORDER BY Field_API_Name__c
    ]) {
      if (
        requestedKeys.contains(
          duplicateKey(existing.Object_Mapping__c, existing.Field_API_Name__c)
        )
      ) {
        duplicateDescriptions.add(
          existing.Field_API_Name__c + ' (' + existing.Name + ')'
        );
      }
    }

    if (!duplicateDescriptions.isEmpty()) {
      throw friendlyError(
        'These fields are already mapped under this Object Mapping: ' +
          String.join(duplicateDescriptions, ', ') +
          '.'
      );
    }
  }

  private static AuraHandledException friendlyError(String message) {
    AuraHandledException ex = new AuraHandledException(message);
    ex.setMessage(message);
    return ex;
  }
}
