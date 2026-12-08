/**
 * End-to-end tests for the LocalLink supplier search used by LocalLink Agent.
 * Exercises the active Flow "LocalLink_Search_Suppliers" (the agent's SearchLocalSuppliers action)
 * against isolated test data (SeeAllData=false), including a 200-record bulk case.
 */
@IsTest
private class LocalLinkSearchSuppliersTest {

    private static final String REQUEST = '400 handmade ceramic table sets, Marrakech, 6 weeks';

    @TestSetup
    static void setup() {
        List<Account> suppliers = new List<Account>{
            supplier('Coop Test Safi', true, 'Documents checked', 'Cooperative', 'Safi',
                     'Category: Ceramics, table sets. Capacity: about 500 sets per month. Distance to Marrakech: about 160 km.'),
            supplier('Coop Test Tamegroute', true, 'Pending', 'Cooperative', 'Zagora',
                     'Category: Ceramics, green-glazed. Capacity: about 150 sets per month.'),
            supplier('Atelier Test Ourika', false, 'Not started', 'Workshop', 'Ourika',
                     'Category: Ceramics. Not opted in. Must never appear.')
        };
        insert suppliers;
    }

    private static Account supplier(String name, Boolean optedIn, String verification,
                                    String supplierType, String city, String description) {
        return new Account(
            Name = name,
            Type = 'Other',
            Opted_In__c = optedIn,
            Verification_Level__c = verification,
            Supplier_Type__c = supplierType,
            BillingCity = city,
            BillingCountry = 'Morocco',
            Description = description
        );
    }

    private static String runSearch(String request) {
        Map<String, Object> params = new Map<String, Object>{ 'buyerRequest' => request };
        Flow.Interview.LocalLink_Search_Suppliers interview =
            new Flow.Interview.LocalLink_Search_Suppliers(params);
        interview.start();
        return (String) interview.getVariableValue('supplierList');
    }

    @IsTest
    static void returnsOnlyOptedInSuppliers() {
        Test.startTest();
        String result = runSearch(REQUEST);
        Test.stopTest();

        Assert.isNotNull(result, 'supplierList should not be null when opted-in suppliers exist');
        Assert.isTrue(result.contains('Coop Test Safi'), 'Opted-in supplier must be returned');
        Assert.isTrue(result.contains('Coop Test Tamegroute'), 'Opted-in supplier with pending verification must be returned');
        Assert.isFalse(result.contains('Atelier Test Ourika'), 'Supplier that has not opted in must never be returned');
    }

    @IsTest
    static void includesFieldsTheAgentNeedsForRanking() {
        Test.startTest();
        String result = runSearch(REQUEST);
        Test.stopTest();

        Assert.isTrue(result.contains('Type: Cooperative'), 'Supplier type must be included');
        Assert.isTrue(result.contains('Verification: Documents checked'), 'Verification level must be included');
        Assert.isTrue(result.contains('Verification: Pending'), 'Pending verification must be visible so the agent can flag the risk');
        Assert.isTrue(result.contains('City: Safi'), 'City must be included');
        Assert.isTrue(result.contains('500 sets per month'), 'Capacity from Description must be included');
        Assert.isTrue(result.contains('160 km'), 'Distance from Description must be included');
    }

    @IsTest
    static void returnsNothingWhenNoSupplierHasOptedIn() {
        List<Account> optedIn = [SELECT Id FROM Account WHERE Opted_In__c = true];
        for (Account a : optedIn) {
            a.Opted_In__c = false;
        }
        update optedIn;

        Test.startTest();
        String result = runSearch(REQUEST);
        Test.stopTest();

        Assert.isTrue(String.isBlank(result), 'No supplier should be returned when nobody has opted in');
    }

    @IsTest
    static void optingOutRemovesSupplierImmediately() {
        Account safi = [SELECT Id FROM Account WHERE Name = 'Coop Test Safi' LIMIT 1];
        safi.Opted_In__c = false;
        update safi;

        Test.startTest();
        String result = runSearch(REQUEST);
        Test.stopTest();

        Assert.isFalse(result.contains('Coop Test Safi'), 'A supplier that opts out must disappear from results');
        Assert.isTrue(result.contains('Coop Test Tamegroute'), 'Other opted-in suppliers must still be returned');
    }

    @IsTest
    static void handlesBulkOf200SuppliersWithinLimits() {
        List<Account> bulkSuppliers = new List<Account>();
        for (Integer i = 0; i < 200; i++) {
            bulkSuppliers.add(supplier('Bulk Supplier ' + i, true, 'Documents checked', 'SME', 'Fes',
                              'Category: Ceramics. Capacity: about 100 sets per month.'));
        }
        insert bulkSuppliers;

        Test.startTest();
        String result = runSearch(REQUEST);
        Integer queriesUsed = Limits.getQueries();
        Test.stopTest();

        Assert.isTrue(result.contains('Bulk Supplier 0'), 'First bulk supplier must be returned');
        Assert.isTrue(result.contains('Bulk Supplier 199'), 'Last bulk supplier must be returned');
        Assert.isFalse(result.contains('Atelier Test Ourika'), 'Opt-in filter must hold at volume');
        Assert.isTrue(queriesUsed <= 2, 'Search must use a single query, not one per supplier. Used: ' + queriesUsed);
    }

    @IsTest
    static void picklistsMatchTheValuesTheAgentExpects() {
        Set<String> verification = new Set<String>();
        for (Schema.PicklistEntry e : Account.Verification_Level__c.getDescribe().getPicklistValues()) {
            verification.add(e.getValue());
        }
        Set<String> supplierTypes = new Set<String>();
        for (Schema.PicklistEntry e : Account.Supplier_Type__c.getDescribe().getPicklistValues()) {
            supplierTypes.add(e.getValue());
        }

        Assert.isTrue(verification.containsAll(new Set<String>{ 'Documents checked', 'Pending', 'Not started' }),
                      'Verification_Level__c picklist values changed');
        Assert.isTrue(supplierTypes.containsAll(new Set<String>{ 'Cooperative', 'Workshop', 'SME' }),
                      'Supplier_Type__c picklist values changed');
    }
}