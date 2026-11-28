// Sample data for exploring the Boundary Application Tracker.
//
// Run:   sf apex run --file scripts/apex/seed-sample-data.apex --target-org <alias>
// Undo:  sf apex run --file scripts/apex/delete-sample-data.apex --target-org <alias>
//
// Creates 3 Boundary Applications, 8 Object Mappings and 22 Field Mappings on Account, Contact,
// Opportunity and Case, using only standard fields that exist in every Developer Edition org.
// Safe to run again: it first deletes the three sample applications by name (their Object and
// Field Mappings go with them through master-detail) and creates them fresh. Records with other
// names are never touched. The running user becomes the technical and business owner.

Set<String> sampleNames = new Set<String>{ 'Northwind ERP', 'Brightwave Marketing Automation', 'Summit Data Warehouse' };
delete [SELECT Id FROM Boundary_Application__c WHERE Name IN :sampleNames];

Id ownerId = UserInfo.getUserId();
Map<String, Boundary_Application__c> appsByName = new Map<String, Boundary_Application__c>{
    'Northwind ERP' => new Boundary_Application__c(
        Name = 'Northwind ERP',
        Application_Type__c = 'ERP',
        Integration_Pattern__c = 'Real-time API',
        Direction__c = 'Bidirectional',
        Criticality__c = 'High',
        Status__c = 'Active',
        Critical_External_Id_Dependent__c = true,
        Technical_Owner__c = ownerId,
        Business_Owner__c = ownerId,
        Documentation_Link__c = 'https://example.com/integrations/northwind-erp'
    ),
    'Brightwave Marketing Automation' => new Boundary_Application__c(
        Name = 'Brightwave Marketing Automation',
        Application_Type__c = 'Marketing Automation',
        Integration_Pattern__c = 'Batch/Scheduled',
        Direction__c = 'Bidirectional',
        Criticality__c = 'Medium',
        Status__c = 'Active',
        Technical_Owner__c = ownerId,
        Business_Owner__c = ownerId,
        Documentation_Link__c = 'https://example.com/integrations/brightwave'
    ),
    'Summit Data Warehouse' => new Boundary_Application__c(
        Name = 'Summit Data Warehouse',
        Application_Type__c = 'Data Warehouse/BI',
        Integration_Pattern__c = 'Batch/Scheduled',
        Direction__c = 'Outbound',
        Criticality__c = 'Low',
        Status__c = 'Active',
        Technical_Owner__c = ownerId,
        Documentation_Link__c = 'https://example.com/integrations/summit-dw'
    )
};
insert appsByName.values();

// Application name | object | operations | sync frequency | days since last validated
List<List<String>> objectMappingSpecs = new List<List<String>>{
    new List<String>{ 'Northwind ERP', 'Account', 'Read;Upsert', 'Real-time', '20' },
    new List<String>{ 'Northwind ERP', 'Opportunity', 'Read;Update', 'Hourly', '45' },
    new List<String>{ 'Northwind ERP', 'Case', 'Create;Read', 'Real-time', '200' },
    new List<String>{ 'Brightwave Marketing Automation', 'Contact', 'Read;Upsert', 'Every 15 minutes', '10' },
    new List<String>{ 'Brightwave Marketing Automation', 'Account', 'Read', 'Nightly batch', '90' },
    new List<String>{ 'Summit Data Warehouse', 'Opportunity', 'Read', 'Nightly batch', '30' },
    new List<String>{ 'Summit Data Warehouse', 'Case', 'Read', 'Daily', '60' },
    // Object-level only, no Field Mappings: shows how an object dependency without field detail looks.
    new List<String>{ 'Summit Data Warehouse', 'Account', 'Read', 'Nightly batch', '30' }
};

Map<String, Object_Mapping__c> mappingsByKey = new Map<String, Object_Mapping__c>();
for (List<String> spec : objectMappingSpecs) {
    mappingsByKey.put(spec[0] + '|' + spec[1], new Object_Mapping__c(
        Boundary_Application__c = appsByName.get(spec[0]).Id,
        Object_API_Name__c = spec[1],
        Operation__c = spec[2],
        Sync_Frequency__c = spec[3],
        Last_Validated_Date__c = Date.today().addDays(-Integer.valueOf(spec[4]))
    ));
}
insert mappingsByKey.values();

// Application name | object | field | is critical | external system field name
List<List<String>> fieldMappingSpecs = new List<List<String>>{
    new List<String>{ 'Northwind ERP', 'Account', 'Name', 'true', 'customer_name' },
    new List<String>{ 'Northwind ERP', 'Account', 'AccountNumber', 'true', 'customer_id' },
    new List<String>{ 'Northwind ERP', 'Account', 'Industry', 'false', 'industry_code' },
    new List<String>{ 'Northwind ERP', 'Account', 'BillingCity', 'false', 'bill_to_city' },
    new List<String>{ 'Northwind ERP', 'Opportunity', 'Amount', 'true', 'order_total' },
    new List<String>{ 'Northwind ERP', 'Opportunity', 'StageName', 'true', 'order_status' },
    new List<String>{ 'Northwind ERP', 'Opportunity', 'CloseDate', 'false', 'expected_ship_date' },
    new List<String>{ 'Northwind ERP', 'Case', 'Subject', 'false', 'rma_title' },
    new List<String>{ 'Northwind ERP', 'Case', 'Status', 'true', 'rma_status' },
    new List<String>{ 'Brightwave Marketing Automation', 'Contact', 'Email', 'true', 'email_address' },
    new List<String>{ 'Brightwave Marketing Automation', 'Contact', 'FirstName', 'false', 'first_name' },
    new List<String>{ 'Brightwave Marketing Automation', 'Contact', 'LastName', 'false', 'last_name' },
    new List<String>{ 'Brightwave Marketing Automation', 'Contact', 'HasOptedOutOfEmail', 'true', 'unsubscribed' },
    new List<String>{ 'Brightwave Marketing Automation', 'Account', 'Industry', 'true', 'segment' },
    new List<String>{ 'Brightwave Marketing Automation', 'Account', 'Name', 'false', 'company' },
    new List<String>{ 'Summit Data Warehouse', 'Opportunity', 'Amount', 'false', 'fact_opportunity.amount' },
    new List<String>{ 'Summit Data Warehouse', 'Opportunity', 'StageName', 'false', 'fact_opportunity.stage' },
    new List<String>{ 'Summit Data Warehouse', 'Opportunity', 'CloseDate', 'false', 'fact_opportunity.close_date' },
    new List<String>{ 'Summit Data Warehouse', 'Case', 'Subject', 'false', 'fact_case.subject' },
    new List<String>{ 'Summit Data Warehouse', 'Case', 'Status', 'true', 'fact_case.status' },
    new List<String>{ 'Summit Data Warehouse', 'Case', 'Priority', 'false', 'fact_case.priority' },
    new List<String>{ 'Summit Data Warehouse', 'Case', 'Origin', 'false', 'fact_case.origin' }
};

List<Field_Mapping__c> fieldMappings = new List<Field_Mapping__c>();
for (List<String> spec : fieldMappingSpecs) {
    fieldMappings.add(new Field_Mapping__c(
        Object_Mapping__c = mappingsByKey.get(spec[0] + '|' + spec[1]).Id,
        Field_API_Name__c = spec[2],
        Is_Critical__c = Boolean.valueOf(spec[3]),
        External_System_Field_Name__c = spec[4]
    ));
}
insert fieldMappings;

System.debug(LoggingLevel.INFO, 'Sample data created: ' + appsByName.size() + ' Boundary Applications, '
    + mappingsByKey.size() + ' Object Mappings, ' + fieldMappings.size() + ' Field Mappings.');
