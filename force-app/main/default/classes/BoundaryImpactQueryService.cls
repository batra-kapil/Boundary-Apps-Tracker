/**
 * Shared query logic for looking up which Boundary Applications are connected to a given
 * Salesforce object or field. The BoundaryImpactService Agentforce/Flow action, the
 * BoundaryImpactMcpResource REST endpoint, the BoundaryImpactController Lightning component
 * controller and the Boundary Search page (BoundarySearchController) all call into this class,
 * so every entry point agrees about which records count as "connected".
 */
public with sharing class BoundaryImpactQueryService {
  /**
   * Finds every Object Mapping (and, when a field is specified, Field Mapping) that connects
   * a Boundary Application to the given Salesforce object or field.
   *
   * When fieldApiName is blank, every Object Mapping for the object is returned, one row per
   * mapping, without field-level detail. When fieldApiName is populated, only Object Mappings
   * that have at least one matching Field Mapping child are returned, one row per matching
   * Field Mapping, with the field-level detail populated. Matching ignores case.
   *
   * @param objectApiName the API name of the Salesforce object to look up, e.g. Account
   * @param fieldApiName the API name of the field to look up, or blank for an object-level check
   * @return one BoundaryMappingRow per matching Object Mapping or Field Mapping record
   */
  public static List<BoundaryMappingRow> findBoundaryMappings(
    String objectApiName,
    String fieldApiName
  ) {
    return findBoundaryMappings(
      new List<ImpactRequest>{ new ImpactRequest(objectApiName, fieldApiName) }
    )[0];
  }

  /**
   * Bulk version of findBoundaryMappings. Answers every request with a single SOQL query, so
   * Flow and Agentforce callers can send many requests in one transaction.
   *
   * @param requests the object/field pairs to check; null entries return an empty list
   * @return one list of rows per request, in the same order as the requests
   */
  public static List<List<BoundaryMappingRow>> findBoundaryMappings(
    List<ImpactRequest> requests
  ) {
    List<List<BoundaryMappingRow>> results = new List<List<BoundaryMappingRow>>();
    if (requests == null || requests.isEmpty()) {
      return results;
    }

    Set<String> objectApiNames = new Set<String>();
    Set<String> fieldApiNames = new Set<String>();
    for (ImpactRequest request : requests) {
      if (request == null || String.isBlank(request.objectApiName)) {
        continue;
      }
      objectApiNames.add(request.objectApiName);
      if (String.isNotBlank(request.fieldApiName)) {
        fieldApiNames.add(request.fieldApiName);
      }
    }

    Map<String, List<MappingWithFields>> mappingsByObject = queryMappings(
      objectApiNames,
      fieldApiNames
    );

    for (ImpactRequest request : requests) {
      results.add(rowsFor(request, mappingsByObject));
    }
    return results;
  }

  /** Maximum rows returned by searchDependencies. The Boundary Search page shows this number. */
  public static final Integer SEARCH_ROW_LIMIT = 500;

  // Every field toRow() reads from an Object Mapping, so search rows match impact rows exactly.
  private static final List<String> OBJECT_MAPPING_FIELDS = new List<String>{
    'Id',
    'Name',
    'Object_API_Name__c',
    'Operation__c',
    'Sync_Frequency__c',
    'Last_Validated_Date__c',
    'Boundary_Application__c',
    'Boundary_Application__r.Name',
    'Boundary_Application__r.Application_Type__c',
    'Boundary_Application__r.Integration_Pattern__c',
    'Boundary_Application__r.Direction__c',
    'Boundary_Application__r.Criticality__c',
    'Boundary_Application__r.Status__c',
    'Boundary_Application__r.Documentation_Link__c',
    'Boundary_Application__r.Critical_External_Id_Dependent__c',
    'Boundary_Application__r.Technical_Owner__r.Name',
    'Boundary_Application__r.Technical_Owner__r.Email',
    'Boundary_Application__r.Business_Owner__r.Name',
    'Boundary_Application__r.Business_Owner__r.Email'
  };

  /**
   * Partial, case-insensitive search across recorded dependencies, used by the Boundary Search
   * page. Matches the object and field API names stored on the mappings (the data model does
   * not store labels). Returns one row per matching Field Mapping. When no field filter and no
   * Is Critical filter is set, Object Mappings with no Field Mappings are included too, one row
   * each with a blank field, so an object-level search lists every application on that object.
   *
   * User input is trimmed, escaped for LIKE (% _ and backslash) and passed only as bind
   * variables. The WHERE clause is assembled from fixed clauses in this method; no user text is
   * concatenated into the query. Queries run in user mode. At most SEARCH_ROW_LIMIT rows return.
   *
   * @param criteria search terms and optional filters; blank values mean no filter
   * @return the matching rows, sorted critical first, and whether the row limit was reached
   * @throws SearchException when Criticality or Status is not an active picklist value
   */
  public static SearchResult searchDependencies(SearchCriteria criteria) {
    SearchResult result = new SearchResult();
    result.rowLimit = SEARCH_ROW_LIMIT;
    if (criteria == null) {
      return result;
    }

    Map<String, Object> binds = new Map<String, Object>{
      'objectPattern' => toLikePattern(criteria.objectName),
      'fieldPattern' => toLikePattern(criteria.fieldName),
      'criticality' => validatedPicklistValue(
        Boundary_Application__c.Criticality__c,
        criteria.criticality
      ),
      'status' => validatedPicklistValue(
        Boundary_Application__c.Status__c,
        criteria.status
      ),
      'rowLimit' => SEARCH_ROW_LIMIT + 1
    };
    Boolean criticalOnly = criteria.criticalOnly == true;

    List<String> fieldFilters = new List<String>{
      'Object_Mapping__r.Object_API_Name__c LIKE :objectPattern',
      'Field_API_Name__c LIKE :fieldPattern'
    };
    addApplicationFilters(fieldFilters, 'Object_Mapping__r.', binds);
    if (criticalOnly) {
      fieldFilters.add('Is_Critical__c = TRUE');
    }

    String fieldMappingQuery =
      'SELECT Id, Name, Field_API_Name__c, Is_Critical__c, External_System_Field_Name__c, Notes__c, ' +
      prefixed(OBJECT_MAPPING_FIELDS, 'Object_Mapping__r.') +
      ' FROM Field_Mapping__c WHERE ' +
      String.join(fieldFilters, ' AND ') +
      ' ORDER BY Is_Critical__c DESC, Object_Mapping__r.Boundary_Application__r.Name, ' +
      'Object_Mapping__r.Object_API_Name__c, Field_API_Name__c LIMIT :rowLimit';

    for (
      Field_Mapping__c fieldMapping : (List<Field_Mapping__c>) Database.queryWithBinds(
        fieldMappingQuery,
        binds,
        AccessLevel.USER_MODE
      )
    ) {
      result.rows.add(toRow(fieldMapping.Object_Mapping__r, fieldMapping));
    }

    Boolean includeUnmappedObjects =
      String.isBlank(criteria.fieldName) &&
      !criticalOnly &&
      result.rows.size() <= SEARCH_ROW_LIMIT;
    if (includeUnmappedObjects) {
      addObjectMappingsWithoutFields(result, binds);
    }

    result.limitReached = result.rows.size() > SEARCH_ROW_LIMIT;
    while (result.rows.size() > SEARCH_ROW_LIMIT) {
      result.rows.remove(result.rows.size() - 1);
    }
    return result;
  }

  private static void addObjectMappingsWithoutFields(
    SearchResult result,
    Map<String, Object> binds
  ) {
    List<String> filters = new List<String>{
      'Object_API_Name__c LIKE :objectPattern',
      'Id NOT IN (SELECT Object_Mapping__c FROM Field_Mapping__c)'
    };
    addApplicationFilters(filters, '', binds);
    binds.put('remaining', SEARCH_ROW_LIMIT + 1 - result.rows.size());

    String objectMappingQuery =
      'SELECT ' +
      String.join(OBJECT_MAPPING_FIELDS, ', ') +
      ' FROM Object_Mapping__c WHERE ' +
      String.join(filters, ' AND ') +
      ' ORDER BY Boundary_Application__r.Name, Object_API_Name__c LIMIT :remaining';

    for (
      Object_Mapping__c mapping : (List<Object_Mapping__c>) Database.queryWithBinds(
        objectMappingQuery,
        binds,
        AccessLevel.USER_MODE
      )
    ) {
      result.rows.add(toRow(mapping, null));
    }
  }

  // Adds the optional application filters. Only fixed clause text is added; values are binds.
  private static void addApplicationFilters(
    List<String> filters,
    String objectMappingPrefix,
    Map<String, Object> binds
  ) {
    if (binds.get('criticality') != null) {
      filters.add(
        objectMappingPrefix +
        'Boundary_Application__r.Criticality__c = :criticality'
      );
    }
    if (binds.get('status') != null) {
      filters.add(
        objectMappingPrefix + 'Boundary_Application__r.Status__c = :status'
      );
    }
  }

  private static String prefixed(List<String> fields, String prefix) {
    List<String> prefixedFields = new List<String>();
    for (String field : fields) {
      prefixedFields.add(prefix + field);
    }
    return String.join(prefixedFields, ', ');
  }

  /**
   * Turns user input into a "contains" LIKE pattern. Escapes the backslash first, then the %
   * and _ wildcards, so "Legacy_Id" matches only that text and not "LegacyXId".
   */
  @TestVisible
  private static String toLikePattern(String userInput) {
    if (String.isBlank(userInput)) {
      return '%';
    }
    String escaped = userInput.trim()
      .replace('\\', '\\\\')
      .replace('%', '\\%')
      .replace('_', '\\_');
    return '%' + escaped + '%';
  }

  // Allowlist check against the field describe, so a filter value is always a real picklist value.
  private static String validatedPicklistValue(
    Schema.SObjectField field,
    String value
  ) {
    if (String.isBlank(value)) {
      return null;
    }
    for (Schema.PicklistEntry entry : field.getDescribe().getPicklistValues()) {
      if (entry.isActive() && entry.getValue() == value) {
        return entry.getValue();
      }
    }
    throw new SearchException(
      '"' +
        value +
        '" is not a valid ' +
        field.getDescribe().getLabel() +
        ' value.'
    );
  }

  private static Map<String, List<MappingWithFields>> queryMappings(
    Set<String> objectApiNames,
    Set<String> fieldApiNames
  ) {
    Map<String, List<MappingWithFields>> mappingsByObject = new Map<String, List<MappingWithFields>>();
    if (objectApiNames.isEmpty()) {
      return mappingsByObject;
    }

    // The SOQL for loop plus the inner loop over the subquery avoids the "too many rows for
    // direct assignment" error when one Object Mapping has more than 200 Field Mappings.
    for (Object_Mapping__c mapping : [
      SELECT
        Id,
        Name,
        Object_API_Name__c,
        Operation__c,
        Sync_Frequency__c,
        Last_Validated_Date__c,
        Boundary_Application__c,
        Boundary_Application__r.Name,
        Boundary_Application__r.Application_Type__c,
        Boundary_Application__r.Integration_Pattern__c,
        Boundary_Application__r.Direction__c,
        Boundary_Application__r.Criticality__c,
        Boundary_Application__r.Status__c,
        Boundary_Application__r.Documentation_Link__c,
        Boundary_Application__r.Critical_External_Id_Dependent__c,
        Boundary_Application__r.Technical_Owner__r.Name,
        Boundary_Application__r.Technical_Owner__r.Email,
        Boundary_Application__r.Business_Owner__r.Name,
        Boundary_Application__r.Business_Owner__r.Email,
        (
          SELECT
            Id,
            Name,
            Field_API_Name__c,
            Is_Critical__c,
            External_System_Field_Name__c,
            Notes__c
          FROM Field_Mappings__r
          WHERE Field_API_Name__c IN :fieldApiNames
          ORDER BY Field_API_Name__c
        )
      FROM Object_Mapping__c
      WHERE Object_API_Name__c IN :objectApiNames
      WITH USER_MODE
      ORDER BY Boundary_Application__r.Name, Name
    ]) {
      MappingWithFields entry = new MappingWithFields(mapping);
      for (Field_Mapping__c fieldMapping : mapping.Field_Mappings__r) {
        entry.fieldMappings.add(fieldMapping);
      }
      String key = mapping.Object_API_Name__c.toLowerCase();
      if (!mappingsByObject.containsKey(key)) {
        mappingsByObject.put(key, new List<MappingWithFields>());
      }
      mappingsByObject.get(key).add(entry);
    }
    return mappingsByObject;
  }

  private static List<BoundaryMappingRow> rowsFor(
    ImpactRequest request,
    Map<String, List<MappingWithFields>> mappingsByObject
  ) {
    List<BoundaryMappingRow> rows = new List<BoundaryMappingRow>();
    if (request == null || String.isBlank(request.objectApiName)) {
      return rows;
    }
    List<MappingWithFields> mappings = mappingsByObject.get(
      request.objectApiName.toLowerCase()
    );
    if (mappings == null) {
      return rows;
    }
    for (MappingWithFields entry : mappings) {
      if (String.isBlank(request.fieldApiName)) {
        rows.add(toRow(entry.mapping, null));
        continue;
      }
      for (Field_Mapping__c fieldMapping : entry.fieldMappings) {
        if (
          fieldMapping.Field_API_Name__c.equalsIgnoreCase(request.fieldApiName)
        ) {
          rows.add(toRow(entry.mapping, fieldMapping));
        }
      }
    }
    return rows;
  }

  private static BoundaryMappingRow toRow(
    Object_Mapping__c mapping,
    Field_Mapping__c fieldMapping
  ) {
    BoundaryMappingRow row = new BoundaryMappingRow();
    Boundary_Application__c application = mapping.Boundary_Application__r;
    row.applicationId = mapping.Boundary_Application__c;
    row.applicationName = application.Name;
    row.applicationType = application.Application_Type__c;
    row.integrationPattern = application.Integration_Pattern__c;
    row.direction = application.Direction__c;
    row.criticality = application.Criticality__c;
    row.status = application.Status__c;
    row.documentationLink = application.Documentation_Link__c;
    row.criticalExternalIdDependent = application.Critical_External_Id_Dependent__c;
    row.technicalOwnerName = application.Technical_Owner__r?.Name;
    row.technicalOwnerEmail = application.Technical_Owner__r?.Email;
    row.businessOwnerName = application.Business_Owner__r?.Name;
    row.businessOwnerEmail = application.Business_Owner__r?.Email;
    row.objectMappingId = mapping.Id;
    row.objectMappingName = mapping.Name;
    row.objectApiName = mapping.Object_API_Name__c;
    row.operation = mapping.Operation__c;
    row.syncFrequency = mapping.Sync_Frequency__c;
    row.lastValidatedDate = mapping.Last_Validated_Date__c;

    if (fieldMapping != null) {
      row.fieldMappingId = fieldMapping.Id;
      row.fieldMappingName = fieldMapping.Name;
      row.fieldApiName = fieldMapping.Field_API_Name__c;
      row.isCriticalField = fieldMapping.Is_Critical__c;
      row.externalSystemFieldName = fieldMapping.External_System_Field_Name__c;
      row.fieldNotes = fieldMapping.Notes__c;
    }

    return row;
  }

  /** One object/field pair to check in a bulk call. */
  public class ImpactRequest {
    public String objectApiName;
    public String fieldApiName;

    public ImpactRequest(String objectApiName, String fieldApiName) {
      this.objectApiName = objectApiName;
      this.fieldApiName = fieldApiName;
    }
  }

  /** Search terms and filters for searchDependencies. Blank values mean no filter. */
  public class SearchCriteria {
    public String objectName;
    public String fieldName;
    public String criticality;
    public String status;
    public Boolean criticalOnly;
  }

  /** Rows from searchDependencies and whether more rows matched than the limit allows. */
  public class SearchResult {
    public List<BoundaryMappingRow> rows = new List<BoundaryMappingRow>();
    public Boolean limitReached = false;
    public Integer rowLimit;
  }

  /** Thrown when a search filter value is not valid. The message is safe to show users. */
  public class SearchException extends Exception {
  }

  private class MappingWithFields {
    Object_Mapping__c mapping;
    List<Field_Mapping__c> fieldMappings = new List<Field_Mapping__c>();

    MappingWithFields(Object_Mapping__c mapping) {
      this.mapping = mapping;
    }
  }

  /**
   * A flat, plain data carrier for one Boundary Application's connection to the requested
   * object or field. Intentionally not annotated with @AuraEnabled or @InvocableVariable:
   * each calling class maps these rows onto its own annotated wrapper type, since the entry
   * points expose slightly different shapes to Flow/Agentforce versus Lightning components.
   */
  public class BoundaryMappingRow {
    public Id applicationId;
    public String applicationName;
    public String applicationType;
    public String integrationPattern;
    public String direction;
    public String criticality;
    public String status;
    public String documentationLink;
    public Boolean criticalExternalIdDependent;
    public String technicalOwnerName;
    public String technicalOwnerEmail;
    public String businessOwnerName;
    public String businessOwnerEmail;
    public Id objectMappingId;
    public String objectMappingName;
    public String objectApiName;
    public String operation;
    public String syncFrequency;
    public Date lastValidatedDate;
    public Id fieldMappingId;
    public String fieldMappingName;
    public String fieldApiName;
    public Boolean isCriticalField;
    public String externalSystemFieldName;
    public String fieldNotes;
  }
}
