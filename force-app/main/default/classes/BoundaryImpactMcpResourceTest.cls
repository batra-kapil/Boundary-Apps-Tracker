/**
 * Tests for the BoundaryImpactMcpResource Apex REST endpoint (GET /services/apexrest/boundaryImpact).
 * Covers the three outcomes (impact found, object tracked but field not tracked, object not
 * tracked) plus the 400 and 403 error paths.
 */
@isTest
private class BoundaryImpactMcpResourceTest {
  private static final String HIGH_APP = 'Test App High 0';
  private static final String LOW_APP = 'Test App Low 0';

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
    Object_Mapping__c highAccount = TestDataFactory.createObjectMapping(
      highApp,
      'Account',
      true
    );
    Object_Mapping__c lowContact = TestDataFactory.createObjectMapping(
      lowApp,
      'Contact',
      true
    );
    TestDataFactory.createFieldMappings(
      highAccount,
      new List<String>{ 'Industry' },
      true,
      true
    );
    TestDataFactory.createFieldMappings(
      lowContact,
      new List<String>{ 'Email' },
      false,
      true
    );
  }

  private static Map<String, Object> callEndpoint(Map<String, String> params) {
    RestRequest request = new RestRequest();
    request.requestURI = '/services/apexrest/boundaryImpact';
    request.httpMethod = 'GET';
    request.params.putAll(params);
    RestContext.request = request;
    RestContext.response = new RestResponse();

    BoundaryImpactMcpResource.checkImpact();

    Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(
      RestContext.response.responseBody.toString()
    );
    body.put('__statusCode', RestContext.response.statusCode);
    return body;
  }

  @isTest
  static void shouldReturn200WithHighCriticalitySummary_WhenImpactFound() {
    Test.startTest();
    Map<String, Object> body = callEndpoint(
      new Map<String, String>{
        'objectApiName' => 'Account',
        'fieldApiName' => 'Industry'
      }
    );
    Test.stopTest();

    Assert.areEqual(200, body.get('__statusCode'), 'Found returns 200');
    Assert.areEqual(true, body.get('hasKnownImpact'), 'Impact found');
    Assert.areEqual('Account', body.get('objectApiName'), 'Echoes object');
    Assert.areEqual('Industry', body.get('fieldApiName'), 'Echoes field');
    List<Object> apps = (List<Object>) body.get('connectedApplications');
    Assert.areEqual(1, apps.size(), 'One connected application');
    Map<String, Object> app = (Map<String, Object>) apps[0];
    Assert.areEqual(HIGH_APP, app.get('name'), 'Application name');
    Assert.areEqual('High', app.get('criticality'), 'Criticality');
    Assert.areEqual(true, app.get('fieldIsCritical'), 'Field is critical');
    Assert.areEqual(
      UserInfo.getUserEmail(),
      app.get('technicalOwner'),
      'Technical owner email'
    );
    Assert.areEqual(
      String.valueOf(Date.today()),
      app.get('lastValidated'),
      'Last validated date as string'
    );
    Assert.areEqual(
      '1 high-criticality integration depends on Account.Industry (' +
        HIGH_APP +
        '). Changing or removing it will likely break it.',
      body.get('summary'),
      'High criticality summary'
    );
  }

  @isTest
  static void shouldSummarizeNonHighApps_WhenNoHighCriticalityMatch() {
    Map<String, Object> body = callEndpoint(
      new Map<String, String>{ 'objectApiName' => 'Contact' }
    );

    Assert.areEqual(200, body.get('__statusCode'), 'Found returns 200');
    Assert.areEqual(true, body.get('hasKnownImpact'), 'Contact is tracked');
    Map<String, Object> app = (Map<String, Object>) ((List<Object>) body.get(
      'connectedApplications'
    ))[0];
    Assert.isFalse(
      app.containsKey('fieldIsCritical'),
      'Object-level response omits fieldIsCritical'
    );
    Assert.areEqual(
      '1 integration depends on Contact (' +
        LOW_APP +
        '), none at high criticality. Review with the application owner before changing it.',
      body.get('summary'),
      'Non-high summary'
    );
  }

  @isTest
  static void shouldListFirstThreeAndCount_WhenManyHighApps() {
    List<Boundary_Application__c> highApps = TestDataFactory.createBoundaryApplications(
      4,
      'High',
      false
    );
    for (Integer i = 0; i < highApps.size(); i++) {
      highApps[i].Name = 'Bulk High ' + i;
    }
    insert highApps;
    TestDataFactory.createObjectMappings(highApps, 'Lead', 'Read', true);

    Map<String, Object> body = callEndpoint(
      new Map<String, String>{ 'objectApiName' => 'Lead' }
    );

    String summary = (String) body.get('summary');
    Assert.isTrue(
      summary.startsWith('4 high-criticality integrations depend on Lead'),
      'Plural summary: ' + summary
    );
    Assert.isTrue(
      summary.contains(', and 1 more)'),
      'Names past three are counted: ' + summary
    );
    Assert.isTrue(
      summary.endsWith('will likely break them.'),
      'Plural pronoun: ' + summary
    );
  }

  @isTest
  static void shouldReturn200ObjectTrackedSummary_WhenFieldNotTracked() {
    Map<String, Object> body = callEndpoint(
      new Map<String, String>{
        'objectApiName' => 'Account',
        'fieldApiName' => 'Phone'
      }
    );

    Assert.areEqual(
      200,
      body.get('__statusCode'),
      'Not found is still a successful check'
    );
    Assert.areEqual(
      false,
      body.get('hasKnownImpact'),
      'No impact for Account.Phone'
    );
    Assert.areEqual(
      0,
      ((List<Object>) body.get('connectedApplications')).size(),
      'Empty list'
    );
    Assert.isTrue(
      ((String) body.get('summary'))
        .startsWith(
          'Account has tracked boundary applications, but none of them document a dependency on the Phone field'
        ),
      'Object tracked, field not tracked summary: ' + body.get('summary')
    );
  }

  @isTest
  static void shouldReturn200ObjectNotTrackedSummary_WhenObjectNotTrackedWithField() {
    Map<String, Object> body = callEndpoint(
      new Map<String, String>{
        'objectApiName' => 'Opportunity',
        'fieldApiName' => 'StageName'
      }
    );

    Assert.areEqual(
      200,
      body.get('__statusCode'),
      'Not tracked is still a successful check'
    );
    Assert.areEqual(
      false,
      body.get('hasKnownImpact'),
      'No impact for Opportunity'
    );
    Assert.areEqual(
      'No boundary applications are tracked for Opportunity at all, so there is no field-level data for StageName either.',
      body.get('summary'),
      'Object not tracked summary'
    );
  }

  @isTest
  static void shouldReturn200ObjectNotTrackedSummary_WhenObjectLevelCheck() {
    Map<String, Object> body = callEndpoint(
      new Map<String, String>{ 'objectApiName' => 'Opportunity' }
    );

    Assert.areEqual(
      false,
      body.get('hasKnownImpact'),
      'No impact for Opportunity'
    );
    Assert.isTrue(
      ((String) body.get('summary'))
        .startsWith(
          'No boundary applications are tracked for Opportunity. This may mean nothing external'
        ),
      'Object-level not tracked summary: ' + body.get('summary')
    );
  }

  @isTest
  static void shouldReturn400_WhenObjectMissing() {
    Map<String, Object> body = callEndpoint(new Map<String, String>());

    Assert.areEqual(
      400,
      body.get('__statusCode'),
      'Missing object is a bad request'
    );
    Assert.areEqual(true, body.get('error'), 'Error flag set');
    Assert.isTrue(
      ((String) body.get('message')).startsWith('objectApiName is required'),
      'Readable message'
    );
  }

  @isTest
  static void shouldReturn400_WhenObjectUnknown() {
    Map<String, Object> body = callEndpoint(
      new Map<String, String>{ 'objectApiName' => 'Not_A_Real_Object__c' }
    );

    Assert.areEqual(
      400,
      body.get('__statusCode'),
      'Unknown object is a bad request'
    );
    Assert.isTrue(
      ((String) body.get('message'))
        .contains(
          'I don\'t recognize the Salesforce object "Not_A_Real_Object__c"'
        ),
      'Names the object'
    );
  }

  @isTest
  static void shouldReturn400_WhenFieldUnknown() {
    Map<String, Object> body = callEndpoint(
      new Map<String, String>{
        'objectApiName' => 'Account',
        'fieldApiName' => 'Not_A_Field__c'
      }
    );

    Assert.areEqual(
      400,
      body.get('__statusCode'),
      'Unknown field is a bad request'
    );
    Assert.isTrue(
      ((String) body.get('message'))
        .contains('I don\'t recognize the field "Not_A_Field__c" on Account'),
      'Names the field'
    );
  }

  @isTest
  static void shouldReturn200_WhenReadOnlyUserCalls() {
    User readOnlyUser = TestDataFactory.createUserWithPermissionSet(
      TestDataFactory.READ_ONLY_PERMISSION_SET
    );
    Map<String, Object> body;

    Test.startTest();
    System.runAs(readOnlyUser) {
      body = callEndpoint(
        new Map<String, String>{ 'objectApiName' => 'Account' }
      );
    }
    Test.stopTest();

    Assert.areEqual(
      200,
      body.get('__statusCode'),
      'Read-only user can call the endpoint'
    );
    Assert.areEqual(
      true,
      body.get('hasKnownImpact'),
      'Read-only user sees the impact'
    );
  }

  @isTest
  static void shouldReturn403_WhenUserHasNoTrackerAccess() {
    User noAccessUser = TestDataFactory.createUserWithPermissionSet(null);
    Map<String, Object> body;

    Test.startTest();
    System.runAs(noAccessUser) {
      body = callEndpoint(
        new Map<String, String>{ 'objectApiName' => 'Account' }
      );
    }
    Test.stopTest();

    Assert.areEqual(
      403,
      body.get('__statusCode'),
      'No object access returns 403'
    );
    Assert.areEqual(true, body.get('error'), 'Error flag set');
  }
}
