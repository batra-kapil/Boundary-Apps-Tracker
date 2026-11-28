/**
 * Controller for the Boundary Search page (boundarySearch LWC). Thin wrapper around
 * BoundaryImpactQueryService.searchDependencies, so search results always agree with the
 * impact checks used by Flow, Agentforce, the REST endpoint and the dashboard.
 */
public with sharing class BoundarySearchController {
  /**
   * @param objectName partial, case-insensitive object API name, for example acc
   * @param fieldName partial, case-insensitive field API name, for example industry
   * @param criticality optional Boundary Application Criticality__c value
   * @param status optional Boundary Application Status__c value
   * @param criticalOnly true to return only Field Mappings marked Is Critical
   * @return the matching dependencies and the row limit
   * @throws AuraHandledException for invalid filters or missing access
   */
  @AuraEnabled(cacheable=true)
  public static SearchResponse searchDependencies(
    String objectName,
    String fieldName,
    String criticality,
    String status,
    Boolean criticalOnly
  ) {
    BoundaryImpactQueryService.SearchCriteria criteria = new BoundaryImpactQueryService.SearchCriteria();
    criteria.objectName = objectName;
    criteria.fieldName = fieldName;
    criteria.criticality = criticality;
    criteria.status = status;
    criteria.criticalOnly = criticalOnly;

    BoundaryImpactQueryService.SearchResult result;
    try {
      result = BoundaryImpactQueryService.searchDependencies(criteria);
    } catch (BoundaryImpactQueryService.SearchException e) {
      throw friendlyError(e.getMessage());
    } catch (QueryException e) {
      throw friendlyError(
        'You do not have permission to search Boundary Application Tracker records. Ask an admin to assign the Boundary Application User permission set.'
      );
    }

    SearchResponse response = new SearchResponse();
    response.rowLimit = result.rowLimit;
    response.limitReached = result.limitReached;
    for (BoundaryImpactQueryService.BoundaryMappingRow row : result.rows) {
      response.rows.add(new SearchRow(row));
    }
    return response;
  }

  private static AuraHandledException friendlyError(String message) {
    AuraHandledException error = new AuraHandledException(message);
    error.setMessage(message);
    return error;
  }

  /** Search results for the component. */
  public class SearchResponse {
    @AuraEnabled
    public List<SearchRow> rows = new List<SearchRow>();
    @AuraEnabled
    public Integer rowLimit;
    @AuraEnabled
    public Boolean limitReached = false;
  }

  /** One dependency: an application, the object it maps and, when recorded, the field. */
  public class SearchRow {
    @AuraEnabled
    public String rowKey;
    @AuraEnabled
    public Id applicationId;
    @AuraEnabled
    public String applicationName;
    @AuraEnabled
    public Id objectMappingId;
    @AuraEnabled
    public String objectApiName;
    @AuraEnabled
    public Id fieldMappingId;
    @AuraEnabled
    public String fieldApiName;
    @AuraEnabled
    public Boolean isCritical;
    @AuraEnabled
    public String operation;
    @AuraEnabled
    public String criticality;
    @AuraEnabled
    public String status;

    SearchRow(BoundaryImpactQueryService.BoundaryMappingRow row) {
      this.rowKey = row.fieldMappingId != null
        ? row.fieldMappingId
        : row.objectMappingId;
      this.applicationId = row.applicationId;
      this.applicationName = row.applicationName;
      this.objectMappingId = row.objectMappingId;
      this.objectApiName = row.objectApiName;
      this.fieldMappingId = row.fieldMappingId;
      this.fieldApiName = row.fieldApiName;
      this.isCritical = row.isCriticalField;
      this.operation = row.operation;
      this.criticality = row.criticality;
      this.status = row.status;
    }
  }
}
