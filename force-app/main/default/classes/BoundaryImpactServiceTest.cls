/**
 * Tests for the BoundaryImpactService invocable action (Flow, Agentforce, Hosted MCP).
 */
@isTest
private class BoundaryImpactServiceTest {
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
    Object_Mapping__c highAccount = TestDataFactory.createObjectMapping(
      highApp,
      'Account',
      true
    );
    TestDataFactory.createObjectMapping(lowApp, 'Account', true);
    TestDataFactory.createFieldMappings(
      highAccount,
      new List<String>{ 'Industry' },
      true,
      true
    );
  }

  private static BoundaryImpactService.Request request(
    String objectApiName,
    String fieldApiName
  ) {
    BoundaryImpactService.Request request = new BoundaryImpactService.Request();
    request.objectApiName = objectApiName;
    request.fieldApiName = fieldApiName;
    return request;
  }

  @isTest
  static void shouldReturnOneResponsePerRequest_WhenImpactFound() {
    List<BoundaryImpactService.Request> requests = new List<BoundaryImpactService.Request>{
      request('Account', null),
      request('Account', 'Industry')
    };

    Test.startTest();
    List<BoundaryImpactService.Response> responses = BoundaryImpactService.checkBoundaryApplicationImpact(
      requests
    );
    Test.stopTest();

    Assert.areEqual(2, responses.size(), 'One response per request, in order');

    BoundaryImpactService.Response objectLevel = responses[0];
    Assert.isTrue(
      objectLevel.hasKnownBoundaryApplications,
      'Account has tracked applications'
    );
    Assert.areEqual(
      2,
      objectLevel.boundaryApplications.size(),
      'Both applications map Account'
    );
    Assert.areEqual(
      '2 boundary applications are connected to object Account. Review each application\'s criticality and Is Critical Field flag before proceeding with the metadata change.',
      objectLevel.summary,
      'Object-level summary text'
    );

    BoundaryImpactService.Response fieldLevel = responses[1];
    Assert.isTrue(
      fieldLevel.hasKnownBoundaryApplications,
      'Account.Industry is tracked'
    );
    Assert.areEqual(
      1,
      fieldLevel.boundaryApplications.size(),
      'Only the High app maps Industry'
    );
    BoundaryImpactService.BoundaryApplicationImpact impact = fieldLevel.boundaryApplications[0];
    Assert.areEqual(HIGH_APP, impact.applicationName, 'High app returned');
    Assert.areEqual('High', impact.criticality, 'Criticality copied');
    Assert.areEqual(true, impact.isCriticalField, 'Industry is critical');
    Assert.areEqual(
      UserInfo.getUserEmail(),
      impact.technicalOwnerEmail,
      'Owner email copied'
    );
    Assert.isTrue(
      fieldLevel.summary.startsWith(
        '1 boundary application is connected to field Industry on object Account.'
      ),
      'Singular field summary: ' + fieldLevel.summary
    );
  }

  @isTest
  static void shouldReportNothingRecorded_WhenObjectNotTracked() {
    List<BoundaryImpactService.Response> responses = BoundaryImpactService.checkBoundaryApplicationImpact(
      new List<BoundaryImpactService.Request>{ request('Opportunity', null) }
    );

    Assert.areEqual(1, responses.size(), 'One response');
    Assert.isFalse(
      responses[0].hasKnownBoundaryApplications,
      'Opportunity is not tracked'
    );
    Assert.areEqual(
      0,
      responses[0].boundaryApplications.size(),
      'Empty application list, never null'
    );
    Assert.areEqual(
      'No known boundary applications are tracked for object Opportunity. No tracked external system depends on this object, based on the current Boundary Application Tracker data.',
      responses[0].summary,
      'Object-level empty summary'
    );
  }

  @isTest
  static void shouldReportNothingRecorded_WhenFieldNotTracked() {
    List<BoundaryImpactService.Response> responses = BoundaryImpactService.checkBoundaryApplicationImpact(
      new List<BoundaryImpactService.Request>{ request('Account', 'Phone') }
    );

    Assert.isFalse(
      responses[0].hasKnownBoundaryApplications,
      'Account.Phone is not tracked'
    );
    Assert.isTrue(
      responses[0]
        .summary.startsWith(
          'No known boundary applications are tracked for field Phone on object Account.'
        ),
      'Field-level empty summary: ' + responses[0].summary
    );
  }

  @isTest
  static void shouldAnswerEveryRequest_WhenCalledWithBulkRequests() {
    Integer bulkCount = 251;
    List<BoundaryImpactService.Request> requests = new List<BoundaryImpactService.Request>();
    for (Integer i = 0; i < bulkCount; i++) {
      requests.add(
        Math.mod(i, 2) == 0
          ? request('Account', 'Industry')
          : request('Opportunity', 'StageName')
      );
    }

    Test.startTest();
    List<BoundaryImpactService.Response> responses = BoundaryImpactService.checkBoundaryApplicationImpact(
      requests
    );
    Integer queriesUsed = Limits.getQueries();
    Test.stopTest();

    Assert.areEqual(bulkCount, responses.size(), 'One response per request');
    Assert.isTrue(
      responses[0].hasKnownBoundaryApplications,
      'Even requests hit Account.Industry'
    );
    Assert.isFalse(
      responses[1].hasKnownBoundaryApplications,
      'Odd requests hit untracked Opportunity'
    );
    Assert.isTrue(
      responses[250].hasKnownBoundaryApplications,
      'Last request answered'
    );
    Assert.areEqual(
      1,
      queriesUsed,
      'The whole batch should be answered with one SOQL query'
    );
  }

  @isTest
  static void shouldReturnNoResponses_WhenRequestListEmpty() {
    Assert.areEqual(
      0,
      BoundaryImpactService.checkBoundaryApplicationImpact(
          new List<BoundaryImpactService.Request>()
        )
        .size(),
      'Empty in, empty out'
    );
  }
}
