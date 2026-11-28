// Removes the sample data created by seed-sample-data.apex. Deletes only the three sample
// Boundary Applications by name; their Object and Field Mappings are deleted with them.
//
// Run: sf apex run --file scripts/apex/delete-sample-data.apex --target-org <alias>

Set<String> sampleNames = new Set<String>{ 'Northwind ERP', 'Brightwave Marketing Automation', 'Summit Data Warehouse' };
List<Boundary_Application__c> sampleApps = [SELECT Id FROM Boundary_Application__c WHERE Name IN :sampleNames];
delete sampleApps;
System.debug(LoggingLevel.INFO, 'Deleted ' + sampleApps.size() + ' sample Boundary Applications.');
