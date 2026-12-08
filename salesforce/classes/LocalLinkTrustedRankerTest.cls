@IsTest
private class LocalLinkTrustedRankerTest {

    private static final String REQUEST = '400 handmade ceramic table sets, Marrakech, 6 weeks';

    private static final String RANKING =
        '{"request":{"product":"ceramic table sets","quantity":400,"city":"Marrakech","deadlineWeeks":6},'
        + '"ranked":[{"name":"Coop Test Safi","capacityMath":"500/month x 6 weeks / 4.3 = 698","capacityByDeadline":698,'
        + '"coversFullQuantity":true,"verification":"Documents checked","reason":"Verified and covers the order","risk":""},'
        + '{"name":"Coop Test Tamegroute","capacityMath":"150/month x 6 weeks / 4.3 = 209","capacityByDeadline":209,'
        + '"coversFullQuantity":false,"verification":"Pending","reason":"Fits the category","risk":"Pending verification"}],'
        + '"splitProposal":[]}';

    @TestSetup
    static void setup() {
        insert new List<Account>{
            supplier('Coop Test Safi', true, 'Documents checked', 'Cooperative', 'Safi', 'Ceramic table sets, 500 sets per month, 160 km from Marrakech'),
            supplier('Coop Test Tamegroute', true, 'Pending', 'Cooperative', 'Tamegroute', 'Green pottery, 150 sets per month'),
            supplier('Atelier Test Ourika', false, 'Documents checked', 'Workshop', 'Ourika', 'Ceramics, 35 km from Marrakech')
        };
    }

    private static Account supplier(String name, Boolean optedIn, String verification, String supplierType, String city, String description) {
        return new Account(
            Name = name,
            Opted_In__c = optedIn,
            Verification_Level__c = verification,
            Supplier_Type__c = supplierType,
            BillingCity = city,
            BillingCountry = 'Morocco',
            Description = description
        );
    }

    private static LocalLinkTrustedRanker.Response rankOne(String request) {
        LocalLinkTrustedRanker.Request req = new LocalLinkTrustedRanker.Request();
        req.buyerRequest = request;
        return LocalLinkTrustedRanker.rank(new List<LocalLinkTrustedRanker.Request>{ req })[0];
    }

    @IsTest
    static void sendsOnlyOptedInSuppliersFromTheFlowAndReturnsRanking() {
        LocalLinkTrustedRanker.mockCompletion = RANKING;

        Test.startTest();
        LocalLinkTrustedRanker.Response res = rankOne(REQUEST);
        Test.stopTest();

        Assert.isTrue(res.success, 'Ranking should succeed');
        Assert.isTrue(res.summary.startsWith('1. Coop Test Safi'), 'Best supplier should be ranked first');
        Assert.isTrue(res.summary.contains('Risk: Pending verification'), 'Pending verification must be flagged');
        Assert.isTrue(LocalLinkTrustedRanker.lastPrompt.contains('Coop Test Safi'), 'Opted-in supplier must reach the model');
        Assert.isTrue(LocalLinkTrustedRanker.lastPrompt.contains('500 sets per month'), 'Capacity must reach the model');
        Assert.isFalse(LocalLinkTrustedRanker.lastPrompt.contains('Atelier Test Ourika'), 'A supplier that has not opted in must never reach the model');
        Assert.isTrue(LocalLinkTrustedRanker.lastPrompt.contains(REQUEST), 'The buyer request must reach the model');
    }

    @IsTest
    static void keepsOnlyTheJsonWhenTheModelWrapsIt() {
        LocalLinkTrustedRanker.mockCompletion = 'Here is the ranking:\n```json\n' + RANKING + '\n```';

        Test.startTest();
        LocalLinkTrustedRanker.Response res = rankOne(REQUEST);
        Test.stopTest();

        Assert.isTrue(res.success, 'A fenced JSON answer should still be parsed');
        Assert.isTrue(res.rankingJson.startsWith('{') && res.rankingJson.endsWith('}'), 'Only the JSON object should be returned');
    }

    @IsTest
    static void summarizesSplitProposal() {
        LocalLinkTrustedRanker.mockCompletion =
            '{"ranked":[{"name":"A","capacityMath":"m","coversFullQuantity":false,"reason":"r","risk":""}],'
            + '"splitProposal":[{"name":"A","quantity":600},{"name":"B","quantity":400}]}';

        Test.startTest();
        LocalLinkTrustedRanker.Response res = rankOne('1000 ceramic sets, Marrakech, 4 weeks');
        Test.stopTest();

        Assert.isTrue(res.summary.contains('(partial)'), 'Partial coverage must be stated');
        Assert.isTrue(res.summary.contains('Split proposal: A: 600, B: 400'), 'Split proposal must be summarized');
    }

    @IsTest
    static void reportsFailureWhenTheModelIsUnavailable() {
        LocalLinkTrustedRanker.mockFailure = true;

        Test.startTest();
        LocalLinkTrustedRanker.Response res = rankOne(REQUEST);
        Test.stopTest();

        Assert.isFalse(res.success, 'Failure must be reported');
        Assert.isNull(res.rankingJson, 'No ranking may be returned on failure');
        Assert.isTrue(res.summary.contains('unavailable'), 'The agent needs a clear unavailable message');
    }

    @IsTest
    static void reportsFailureWhenTheModelDoesNotReturnJson() {
        LocalLinkTrustedRanker.mockCompletion = 'Sorry, I cannot help with that.';

        Test.startTest();
        LocalLinkTrustedRanker.Response res = rankOne(REQUEST);
        Test.stopTest();

        Assert.isFalse(res.success, 'Non-JSON output must not be treated as a ranking');
    }

    @IsTest
    static void reportsFailureOnEmptyModelResponse() {
        LocalLinkTrustedRanker.mockCompletion = null;

        Test.startTest();
        LocalLinkTrustedRanker.Response res = rankOne(REQUEST);
        Test.stopTest();

        Assert.isFalse(res.success, 'An empty response must be reported as a failure');
    }

    @IsTest
    static void skipsTheModelWhenNoSupplierHasOptedIn() {
        List<Account> optedIn = [SELECT Id FROM Account WHERE Opted_In__c = true];
        for (Account a : optedIn) {
            a.Opted_In__c = false;
        }
        update optedIn;

        Test.startTest();
        LocalLinkTrustedRanker.Response res = rankOne(REQUEST);
        Test.stopTest();

        Assert.isTrue(res.success, 'No suppliers is a valid answer, not an error');
        Assert.areEqual(0, LocalLinkTrustedRanker.modelCalls, 'The model must not be called without suppliers');
        Assert.isTrue(res.summary.contains('No opted-in supplier'), 'The agent must say no supplier is available');
    }

    @IsTest
    static void handlesBulkRequestsWithOneFlowRun() {
        LocalLinkTrustedRanker.mockCompletion = RANKING;
        List<LocalLinkTrustedRanker.Request> requests = new List<LocalLinkTrustedRanker.Request>();
        for (Integer i = 0; i < 200; i++) {
            LocalLinkTrustedRanker.Request req = new LocalLinkTrustedRanker.Request();
            req.buyerRequest = REQUEST;
            requests.add(req);
        }

        Test.startTest();
        List<LocalLinkTrustedRanker.Response> results = LocalLinkTrustedRanker.rank(requests);
        Integer queries = Limits.getQueries();
        Test.stopTest();

        Assert.areEqual(200, results.size(), 'Every request needs a response');
        Assert.areEqual(200, LocalLinkTrustedRanker.modelCalls, 'One model call per request');
        Assert.isTrue(queries <= 2, 'The supplier search must run once for the whole batch, not per request');
    }

    @IsTest
    static void emptyRankingGivesClearMessage() {
        LocalLinkTrustedRanker.mockCompletion = '{"ranked":[],"splitProposal":[]}';

        Test.startTest();
        LocalLinkTrustedRanker.Response res = rankOne('500 laptops, Casablanca, 2 weeks');
        Test.stopTest();

        Assert.isTrue(res.success, 'An empty ranking is a valid answer');
        Assert.areEqual('No suitable opted-in supplier found for this request.', res.summary, 'The agent must not invent suppliers');
    }

    @IsTest
    static void returnsNothingForAnEmptyBatch() {
        Assert.areEqual(0, LocalLinkTrustedRanker.rank(new List<LocalLinkTrustedRanker.Request>()).size(), 'Empty batch returns no responses');
    }
}