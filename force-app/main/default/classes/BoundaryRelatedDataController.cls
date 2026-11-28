/**
 * Read-only related data for record pages. Field_Mapping__c is a grandchild of
 * Boundary_Application__c, so a standard related list cannot show it on the application record.
 * This controller returns the Field Mappings related to any record in the chain:
 *
 *   Boundary Application -> every Field Mapping across all its Object Mappings
 *   Object Mapping       -> its own Field Mappings
 *   Field Mapping        -> its siblings under the same Object Mapping (excluding itself)
 *
 * Queries run in user mode, so object, field and sharing access apply. Critical fields sort first.
 */
public with sharing class BoundaryRelatedDataController {
  /** Maximum rows returned; the component says so when the limit is reached. */
  public static final Integer ROW_LIMIT = 1000;

  /**
   * @param recordId a Boundary Application, Object Mapping or Field Mapping Id
   * @return the related Field Mappings, critical first, then by object and field API name
   * @throws AuraHandledException when the Id is not one of the three tracker objects, or the
   *         user cannot read Field Mappings
   */
  @AuraEnabled(cacheable=true)
  public static RelatedFieldMappings getRelatedFieldMappings(Id recordId) {
    if (recordId == null) {
      throw friendlyError('A record Id is required.');
    }

    Schema.SObjectType recordType = recordId.getSobjectType();
    Id applicationId;
    Id objectMappingId;
    Id excludedFieldMappingId;
    RelatedFieldMappings result = new RelatedFieldMappings();

    try {
      if (recordType == Boundary_Application__c.SObjectType) {
        applicationId = recordId;
        result.scope = 'application';
      } else if (recordType == Object_Mapping__c.SObjectType) {
        objectMappingId = recordId;
        result.scope = 'objectMapping';
      } else if (recordType == Field_Mapping__c.SObjectType) {
        excludedFieldMappingId = recordId;
        objectMappingId = parentObjectMappingId(recordId);
        result.scope = 'siblings';
      } else {
        throw friendlyError(
          'Related Field Mappings are only available on Boundary Application, Object Mapping and Field Mapping records.'
        );
      }
      result.rows = queryRows(
        applicationId,
        objectMappingId,
        excludedFieldMappingId
      );
    } catch (QueryException e) {
      throw friendlyError(
        'You do not have permission to view Field Mappings. Ask an admin to assign the Boundary Application User permission set.'
      );
    }

    result.rowLimit = ROW_LIMIT;
    result.limitReached = result.rows.size() > ROW_LIMIT;
    if (result.limitReached) {
      result.rows.remove(ROW_LIMIT);
    }
    return result;
  }

  private static Id parentObjectMappingId(Id fieldMappingId) {
    List<Field_Mapping__c> fieldMappings = [
      SELECT Object_Mapping__c
      FROM Field_Mapping__c
      WHERE Id = :fieldMappingId
      WITH USER_MODE
      LIMIT 1
    ];
    return fieldMappings.isEmpty() ? null : fieldMappings[0].Object_Mapping__c;
  }

  private static List<FieldMappingRow> queryRows(
    Id applicationId,
    Id objectMappingId,
    Id excludedFieldMappingId
  ) {
    List<FieldMappingRow> rows = new List<FieldMappingRow>();
    if (applicationId == null && objectMappingId == null) {
      return rows;
    }
    // One extra row tells the caller the limit was reached without a separate COUNT() query.
    Integer queryLimit = ROW_LIMIT + 1;

    for (Field_Mapping__c fieldMapping : [
      SELECT
        Id,
        Name,
        Field_API_Name__c,
        Is_Critical__c,
        External_System_Field_Name__c,
        Object_Mapping__c,
        Object_Mapping__r.Name,
        Object_Mapping__r.Object_API_Name__c,
        Object_Mapping__r.Operation__c
      FROM Field_Mapping__c
      // Only one of the two Ids is set; a null bind matches nothing on these required fields.
      WHERE
        (Object_Mapping__r.Boundary_Application__c = :applicationId
        OR Object_Mapping__c = :objectMappingId)
        AND Id != :excludedFieldMappingId
      WITH USER_MODE
      ORDER BY
        Is_Critical__c DESC,
        Object_Mapping__r.Object_API_Name__c,
        Field_API_Name__c,
        Name
      LIMIT :queryLimit
    ]) {
      FieldMappingRow row = new FieldMappingRow();
      row.id = fieldMapping.Id;
      row.name = fieldMapping.Name;
      row.fieldApiName = fieldMapping.Field_API_Name__c;
      row.isCritical = fieldMapping.Is_Critical__c;
      row.externalSystemFieldName = fieldMapping.External_System_Field_Name__c;
      row.objectMappingId = fieldMapping.Object_Mapping__c;
      row.objectMappingName = fieldMapping.Object_Mapping__r.Name;
      row.objectApiName = fieldMapping.Object_Mapping__r.Object_API_Name__c;
      row.operation = fieldMapping.Object_Mapping__r.Operation__c;
      rows.add(row);
    }
    return rows;
  }

  private static AuraHandledException friendlyError(String message) {
    AuraHandledException error = new AuraHandledException(message);
    error.setMessage(message);
    return error;
  }

  /** Result for the boundaryRelatedFieldMappings component. */
  public class RelatedFieldMappings {
    /** application, objectMapping or siblings */
    @AuraEnabled
    public String scope;
    @AuraEnabled
    public List<FieldMappingRow> rows = new List<FieldMappingRow>();
    @AuraEnabled
    public Integer rowLimit;
    @AuraEnabled
    public Boolean limitReached = false;
  }

  /** One Field Mapping shaped for lightning-datatable. */
  public class FieldMappingRow {
    @AuraEnabled
    public Id id;
    @AuraEnabled
    public String name;
    @AuraEnabled
    public String fieldApiName;
    @AuraEnabled
    public Boolean isCritical;
    @AuraEnabled
    public String externalSystemFieldName;
    @AuraEnabled
    public Id objectMappingId;
    @AuraEnabled
    public String objectMappingName;
    @AuraEnabled
    public String objectApiName;
    @AuraEnabled
    public String operation;
  }
}
