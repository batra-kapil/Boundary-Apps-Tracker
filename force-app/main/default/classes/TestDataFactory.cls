/**
 * Centralized test data for the Boundary Application Tracker. Builds Boundary Applications,
 * Object Mappings and Field Mappings with picklist values read from the live field describe,
 * so the tests keep working if an admin renames or deactivates a value.
 */
@isTest
public class TestDataFactory {
  public static final String READ_ONLY_PERMISSION_SET = 'Boundary_Application_User';
  public static final String ADMIN_PERMISSION_SET = 'Boundary_Applications_Admin';
  private static final String MINIMUM_ACCESS_PROFILE = 'Minimum Access - Salesforce';

  /**
   * Returns the preferred picklist value when it is active on the field, otherwise the first
   * active value. Fails the test if the field has no active values at all.
   *
   * @param field the picklist or multi-select picklist field
   * @param preferredValue the value the caller would like, may be null
   * @return an active picklist value for the field
   */
  public static String picklistValue(
    Schema.SObjectField field,
    String preferredValue
  ) {
    List<Schema.PicklistEntry> entries = field.getDescribe()
      .getPicklistValues();
    String firstActive;
    for (Schema.PicklistEntry entry : entries) {
      if (!entry.isActive()) {
        continue;
      }
      if (firstActive == null) {
        firstActive = entry.getValue();
      }
      if (entry.getValue() == preferredValue) {
        return entry.getValue();
      }
    }
    Assert.isNotNull(
      firstActive,
      'Picklist field ' + field + ' has no active values'
    );
    return firstActive;
  }

  // Boundary Applications

  /**
   * @param count number of records to build
   * @param criticality preferred Criticality__c value, for example High
   * @param doInsert true to insert the records
   * @return the Boundary Applications
   */
  public static List<Boundary_Application__c> createBoundaryApplications(
    Integer count,
    String criticality,
    Boolean doInsert
  ) {
    String applicationType = picklistValue(
      Boundary_Application__c.Application_Type__c,
      'ERP'
    );
    String pattern = picklistValue(
      Boundary_Application__c.Integration_Pattern__c,
      'Real-time API'
    );
    String direction = picklistValue(
      Boundary_Application__c.Direction__c,
      'Bidirectional'
    );
    String criticalityValue = picklistValue(
      Boundary_Application__c.Criticality__c,
      criticality
    );
    String status = picklistValue(Boundary_Application__c.Status__c, 'Active');

    List<Boundary_Application__c> applications = new List<Boundary_Application__c>();
    for (Integer i = 0; i < count; i++) {
      applications.add(
        new Boundary_Application__c(
          Name = 'Test App ' + criticalityValue + ' ' + i,
          Application_Type__c = applicationType,
          Integration_Pattern__c = pattern,
          Direction__c = direction,
          Criticality__c = criticalityValue,
          Status__c = status,
          Technical_Owner__c = UserInfo.getUserId(),
          Business_Owner__c = UserInfo.getUserId(),
          Documentation_Link__c = 'https://example.com/docs/' + i
        )
      );
    }
    if (doInsert) {
      insert applications;
    }
    return applications;
  }

  /**
   * @param criticality preferred Criticality__c value
   * @param doInsert true to insert the record
   * @return one Boundary Application
   */
  public static Boundary_Application__c createBoundaryApplication(
    String criticality,
    Boolean doInsert
  ) {
    return createBoundaryApplications(1, criticality, doInsert)[0];
  }

  // Object Mappings

  /**
   * Builds one Object Mapping per application for the given object.
   *
   * @param applications parent Boundary Applications (must be inserted)
   * @param objectApiName value for Object_API_Name__c
   * @param operation semicolon separated Operation__c value, for example Read;Upsert
   * @param doInsert true to insert the records
   * @return the Object Mappings, in the same order as the applications
   */
  public static List<Object_Mapping__c> createObjectMappings(
    List<Boundary_Application__c> applications,
    String objectApiName,
    String operation,
    Boolean doInsert
  ) {
    String syncFrequency = picklistValue(
      Object_Mapping__c.Sync_Frequency__c,
      'Nightly batch'
    );
    List<Object_Mapping__c> mappings = new List<Object_Mapping__c>();
    for (Boundary_Application__c application : applications) {
      mappings.add(
        new Object_Mapping__c(
          Boundary_Application__c = application.Id,
          Object_API_Name__c = objectApiName,
          Operation__c = operation,
          Sync_Frequency__c = syncFrequency,
          Last_Validated_Date__c = Date.today()
        )
      );
    }
    if (doInsert) {
      insert mappings;
    }
    return mappings;
  }

  /**
   * @param application parent Boundary Application (must be inserted)
   * @param objectApiName value for Object_API_Name__c
   * @param doInsert true to insert the record
   * @return one Object Mapping with a Read operation
   */
  public static Object_Mapping__c createObjectMapping(
    Boundary_Application__c application,
    String objectApiName,
    Boolean doInsert
  ) {
    String read = picklistValue(Object_Mapping__c.Operation__c, 'Read');
    return createObjectMappings(
      new List<Boundary_Application__c>{ application },
      objectApiName,
      read,
      doInsert
    )[0];
  }

  // Field Mappings

  /**
   * Builds one Field Mapping per field API name under a single Object Mapping.
   *
   * @param objectMapping parent Object Mapping (must be inserted)
   * @param fieldApiNames field API names to map
   * @param isCritical value for Is_Critical__c
   * @param doInsert true to insert the records
   * @return the Field Mappings
   */
  public static List<Field_Mapping__c> createFieldMappings(
    Object_Mapping__c objectMapping,
    List<String> fieldApiNames,
    Boolean isCritical,
    Boolean doInsert
  ) {
    List<Field_Mapping__c> mappings = new List<Field_Mapping__c>();
    for (String fieldApiName : fieldApiNames) {
      mappings.add(
        new Field_Mapping__c(
          Object_Mapping__c = objectMapping.Id,
          Field_API_Name__c = fieldApiName,
          Is_Critical__c = isCritical,
          External_System_Field_Name__c = 'ext_' + fieldApiName
        )
      );
    }
    if (doInsert) {
      insert mappings;
    }
    return mappings;
  }

  // Users

  /**
   * Creates a Minimum Access user, optionally assigned one of the tracker permission sets.
   * Runs the setup DML as the current user to avoid mixed DML errors in the calling test.
   *
   * @param permissionSetName permission set API name, or null for no tracker access
   * @return the inserted user
   */
  public static User createUserWithPermissionSet(String permissionSetName) {
    Profile minimumAccess = [
      SELECT Id
      FROM Profile
      WHERE Name = :MINIMUM_ACCESS_PROFILE
      LIMIT 1
    ];
    String uniqueKey =
      String.valueOf(Crypto.getRandomInteger()).replace('-', '') +
      String.valueOf(Datetime.now().getTime());
    User testUser = new User(
      FirstName = 'Boundary',
      LastName = 'Tester',
      Alias = 'btest',
      Email = 'boundary.tester@example.com',
      Username = 'boundary.tester.' + uniqueKey + '@example.com',
      ProfileId = minimumAccess.Id,
      TimeZoneSidKey = 'America/Los_Angeles',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US'
    );

    System.runAs(new User(Id = UserInfo.getUserId())) {
      insert testUser;
      if (String.isNotBlank(permissionSetName)) {
        PermissionSet permissionSet = [
          SELECT Id
          FROM PermissionSet
          WHERE Name = :permissionSetName
          LIMIT 1
        ];
        insert new PermissionSetAssignment(
          AssigneeId = testUser.Id,
          PermissionSetId = permissionSet.Id
        );
      }
    }
    return testUser;
  }
}
