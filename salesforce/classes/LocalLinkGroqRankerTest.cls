@IsTest
private class LocalLinkGroqRankerTest {

    private static final String RANKING =
        '{"request":{"product":"ceramic table sets","quantity":400,"city":"Marrakech","deadlineWeeks":6},'
        + '"ranked":[{"name":"Coop Test Safi","capacityMath":"500/month x 6 weeks / 4.3 = 698","capacityByDeadline":698,'
        + '"coversFullQuantity":true,"verification":"Documents checked","reason":"Ceramics specialist, 160 km","risk":""},'
        + '{"name":"Coop Test Tamegroute","capacityMath":"150/month x 6 weeks / 4.3 = 209","capacityByDeadline":209,'
        + '"coversFullQuantity":false,"verification":"Pending","reason":"Green-glazed ceramics","risk":"Verification pending"}],'
        + '"splitProposal":[]}';

    private class GroqMock implements HttpCalloutMock {
        Integer status;
        String content;
        String lastBody;
        String lastEndpoint;
        GroqMock(Integer status, String content) { this.status = status; this.content = content; }
        public HttpResponse respond(HttpRequest req) {
            lastBody = req.getBody();
            lastEndpoint = req.getEndpoint();
            HttpResponse res = new HttpResponse();
            res.setStatusCode(status);
            res.setBody(JSON.serialize(new Map<String, Object>{
                'choices' => new List<Object>{
                    new Map<String, Object>{ 'message' => new Map<String, Object>{ 'role' => 'assistant', 'content' => content } }
                }
            }));
            return res;
        }
    }

    @TestSetup
    static void setup() {
        insert new List<Account>{
            supplier('Coop Test Safi', true, 'Documents checked', 'Safi', 'Ceramics. Capacity: about 500 sets per month.'),
            supplier('Coop Test Tamegroute', true, 'Pending', 'Zagora', 'Ceramics, green-glazed. Capacity: about 150 sets per month.'),
            supplier('Atelier Test Ourika', false, 'Not started', 'Ourika', 'Ceramics. Not opted in.')
        };
    }

    private static Account supplier(String name, Boolean optedIn, String verification, String city, String description) {
        return new Account(Name = name, Type = 'Other', Opted_In__c = optedIn, Verification_Level__c = verification,
                           Supplier_Type__c = 'Cooperative', BillingCity = city, Description = description);
    }

    private static LocalLinkGroqRanker.Response runOne(String text) {
        LocalLinkGroqRanker.Request req = new LocalLinkGroqRanker.Request();
        req.buyerRequest = text;
        return LocalLinkGroqRanker.rank(new List<LocalLinkGroqRanker.Request>{ req })[0];
    }

    @IsTest
    static void sendsOnlyOptedInSuppliersToGroqAndReturnsRanking() {
        GroqMock mock = new GroqMock(200, RANKING);
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        LocalLinkGroqRanker.Response res = runOne('400 ceramic table sets, Marrakech, 6 weeks');
        Test.stopTest();

        Assert.isTrue(res.success, 'Ranking should succeed');
        Assert.areEqual('callout:Groq_API/openai/v1/chat/completions', mock.lastEndpoint, 'Must use the Named Credential');
        Assert.isTrue(mock.lastBody.contains('Coop Test Safi'), 'Opted-in supplier must be sent');
        Assert.isTrue(mock.lastBody.contains('Coop Test Tamegroute'), 'Opted-in supplier must be sent');
        Assert.isFalse(mock.lastBody.contains('Atelier Test Ourika'), 'Supplier that has not opted in must never leave Salesforce');
        Assert.isTrue(mock.lastBody.contains(LocalLinkGroqRanker.MODEL), 'Configured Groq model must be used');
        Assert.isTrue(mock.lastBody.contains('json_object'), 'JSON mode must be requested');
        Assert.isTrue(res.summary.startsWith('1. Coop Test Safi'), 'Best supplier first: ' + res.summary);
        Assert.isTrue(res.summary.contains('(covers the full quantity)'), 'Coverage must be stated');
        Assert.isTrue(res.summary.contains('Risk: Verification pending'), 'Pending verification must be flagged');
        Assert.isNotNull(res.rankingJson, 'Raw JSON must be returned for the agent');
    }

    @IsTest
    static void summarizesSplitProposal() {
        String withSplit = '{"ranked":[{"name":"A","capacityMath":"x","coversFullQuantity":false,"reason":"r","risk":""}],'
            + '"splitProposal":[{"name":"A","quantity":600},{"name":"B","quantity":400}]}';
        Test.setMock(HttpCalloutMock.class, new GroqMock(200, withSplit));

        Test.startTest();
        LocalLinkGroqRanker.Response res = runOne('1000 ceramic sets in 4 weeks');
        Test.stopTest();

        Assert.isTrue(res.summary.contains('(partial)'), 'Partial coverage must be stated');
        Assert.isTrue(res.summary.contains('Split proposal: A: 600, B: 400'), res.summary);
    }

    @IsTest
    static void reportsFailureWhenGroqErrors() {
        Test.setMock(HttpCalloutMock.class, new GroqMock(401, '{}'));

        Test.startTest();
        LocalLinkGroqRanker.Response res = runOne('400 ceramic table sets');
        Test.stopTest();

        Assert.isFalse(res.success, 'HTTP error must be reported as failure');
        Assert.isTrue(res.summary.contains('HTTP 401'), res.summary);
        Assert.isNull(res.rankingJson, 'No ranking on failure');
    }

    @IsTest
    static void reportsFailureWhenGroqReturnsInvalidJson() {
        Test.setMock(HttpCalloutMock.class, new GroqMock(200, 'not json'));

        Test.startTest();
        LocalLinkGroqRanker.Response res = runOne('400 ceramic table sets');
        Test.stopTest();

        Assert.isFalse(res.success, 'Invalid model output must not crash the agent');
        Assert.isTrue(res.summary.startsWith('Ranking service unavailable'), res.summary);
    }

    @IsTest
    static void skipsCalloutWhenNoSupplierHasOptedIn() {
        List<Account> optedIn = [SELECT Id FROM Account WHERE Opted_In__c = true];
        for (Account a : optedIn) { a.Opted_In__c = false; }
        update optedIn;
        GroqMock mock = new GroqMock(200, RANKING);
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        LocalLinkGroqRanker.Response res = runOne('400 ceramic table sets');
        Test.stopTest();

        Assert.isTrue(res.success);
        Assert.isNull(mock.lastBody, 'No data should be sent to Groq when there is nothing to rank');
        Assert.isTrue(res.summary.contains('No opted-in supplier'), res.summary);
    }

    @IsTest
    static void handlesBulkRequestsWithOneQuery() {
        List<Account> bulkSuppliers = new List<Account>();
        for (Integer i = 0; i < 200; i++) {
            bulkSuppliers.add(supplier('Bulk Supplier ' + i, true, 'Documents checked', 'Fes', 'Ceramics. Capacity: about 100 sets per month.'));
        }
        insert bulkSuppliers;
        Test.setMock(HttpCalloutMock.class, new GroqMock(200, RANKING));

        List<LocalLinkGroqRanker.Request> reqs = new List<LocalLinkGroqRanker.Request>();
        for (Integer i = 0; i < 5; i++) {
            LocalLinkGroqRanker.Request r = new LocalLinkGroqRanker.Request();
            r.buyerRequest = 'Request ' + i;
            reqs.add(r);
        }

        Test.startTest();
        List<LocalLinkGroqRanker.Response> res = LocalLinkGroqRanker.rank(reqs);
        Integer queries = Limits.getQueries();
        Test.stopTest();

        Assert.areEqual(5, res.size(), 'One response per request');
        Assert.areEqual(1, queries, 'Suppliers must be read with a single query for the whole batch');
    }

    @IsTest
    static void emptyRankingGivesClearMessage() {
        Test.setMock(HttpCalloutMock.class, new GroqMock(200, '{"ranked":[],"splitProposal":[]}'));

        Test.startTest();
        LocalLinkGroqRanker.Response res = runOne('500 solar panels');
        Test.stopTest();

        Assert.isTrue(res.success);
        Assert.areEqual('No suitable opted-in supplier found for this request.', res.summary);
    }
}