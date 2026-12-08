/**
 * LocalLinkScoredRanker end to end with the real Flow and a mocked model:
 * the model only reads; the score comes from Apex.
 */
@IsTest
private class LocalLinkScoredRankerTest {

    static final String REQUEST = '400 handmade ceramic table sets, Marrakech, 6 weeks';

    @TestSetup
    static void setup() {
        insert new List<Account>{
            supplier('Coop Test Safi', true, 'Documents checked', 'Safi',
                     'Category: Ceramics, table sets. Capacity: about 500 sets per month. Distance to Marrakech: about 160 km.'),
            supplier('Coop Test Tamegroute', true, 'Pending', 'Zagora',
                     'Category: Ceramics, green-glazed. Capacity: about 150 sets per month. Distance to Marrakech: about 360 km.'),
            supplier('Coop Test Argan', true, 'Documents checked', 'Essaouira',
                     'Category: Argan oil. Capacity: about 2,000 bottles per month.'),
            supplier('Atelier Test Ourika', false, 'Not started', 'Ourika',
                     'Category: Ceramics. Capacity: about 120 sets per month. Not opted in.')
        };
    }

    static Account supplier(String name, Boolean optedIn, String verification, String city, String description) {
        return new Account(Name = name, Type = 'Other', Opted_In__c = optedIn, Verification_Level__c = verification,
                           Supplier_Type__c = 'Cooperative', BillingCity = city, BillingCountry = 'Morocco',
                           Description = description);
    }

    static String modelReply(String extraFit) {
        return 'Here you go:\n{"request":{"product":"handmade ceramic table sets","quantity":400,"city":"Marrakech","deadlineWeeks":6},'
            + '"fit":[{"name":"Coop Test Safi","categoryFit":1,"why":"ceramic table sets"},'
            + '{"name":"Coop Test Tamegroute","categoryFit":1,"why":"ceramic tableware"},'
            + '{"name":"Coop Test Argan","categoryFit":0,"why":"argan oil"}' + extraFit + ']}\nHope this helps.';
    }

    static LocalLinkScoredRanker.Response run(String request) {
        LocalLinkScoredRanker.Request req = new LocalLinkScoredRanker.Request();
        req.buyerRequest = request;
        return LocalLinkScoredRanker.rank(new List<LocalLinkScoredRanker.Request>{ req })[0];
    }

    @IsTest
    static void scoresInApexAndRanksVerifiedCoveringSupplierFirst() {
        LocalLinkScoredRanker.mockCompletion = modelReply('');
        Test.startTest();
        LocalLinkScoredRanker.Response res = run(REQUEST);
        Test.stopTest();

        Assert.isTrue(res.success, res.summary);
        Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(res.rankingJson);
        List<Object> ranked = (List<Object>) parsed.get('ranked');
        Assert.areEqual(2, ranked.size(), 'Argan oil does not fit ceramics and is not shown');
        Map<String, Object> first = (Map<String, Object>) ranked[0];
        Assert.areEqual('Coop Test Safi', first.get('name'));
        Assert.areEqual(96, first.get('matchScore'));
        Assert.isNotNull(first.get('breakdown'));
        Assert.isTrue(res.summary.startsWith('1. Coop Test Safi - match 96/100 - 500/month x 6 weeks / 4.3 = 698 (covers the full quantity)'),
            res.summary);
        Assert.isTrue(res.summary.contains('Risk: Covers 209 of 400'), res.summary);
    }

    @IsTest
    static void neverScoresASupplierThatHasNotOptedIn() {
        LocalLinkScoredRanker.mockCompletion = modelReply(',{"name":"Atelier Test Ourika","categoryFit":1,"why":"ceramics"}');
        Test.startTest();
        LocalLinkScoredRanker.Response res = run(REQUEST);
        Test.stopTest();

        Assert.isFalse(LocalLinkScoredRanker.lastPrompt.contains('Atelier Test Ourika'), 'Never sent to the model');
        Assert.isFalse(res.rankingJson.contains('Atelier Test Ourika'), 'Even if the model names it, it is not scored');
    }

    @IsTest
    static void modelOnlyReadsItIsToldNotToRank() {
        LocalLinkScoredRanker.mockCompletion = modelReply('');
        Test.startTest();
        run(REQUEST);
        Test.stopTest();
        Assert.isTrue(LocalLinkScoredRanker.lastPrompt.contains('You do NOT rank, score'));
        Assert.areEqual(1, LocalLinkScoredRanker.modelCalls);
    }

    @IsTest
    static void reportsFailureWhenTheModelIsUnavailable() {
        LocalLinkScoredRanker.mockFailure = true;
        Test.startTest();
        LocalLinkScoredRanker.Response res = run(REQUEST);
        Test.stopTest();
        Assert.isFalse(res.success);
        Assert.isTrue(res.summary.startsWith('Ranking service unavailable'));
    }

    @IsTest
    static void reportsFailureWhenTheModelDoesNotReturnJson() {
        LocalLinkScoredRanker.mockCompletion = 'Sorry, I cannot help.';
        Test.startTest();
        LocalLinkScoredRanker.Response res = run(REQUEST);
        Test.stopTest();
        Assert.isFalse(res.success);
    }

    @IsTest
    static void skipsTheModelWhenNoSupplierHasOptedIn() {
        List<Account> all = [SELECT Id FROM Account WHERE Opted_In__c = true];
        for (Account a : all) a.Opted_In__c = false;
        update all;
        Test.startTest();
        LocalLinkScoredRanker.Response res = run(REQUEST);
        Test.stopTest();
        Assert.isTrue(res.success);
        Assert.areEqual(0, LocalLinkScoredRanker.modelCalls);
        Assert.areEqual('No opted-in supplier is available in LocalLink yet.', res.summary);
    }

    @IsTest
    static void missingRequestFieldsBecomeNeutralNotGuessed() {
        LocalLinkScoredRanker.mockCompletion = '{"request":{"product":"ceramic plates","quantity":null,"city":null,"deadlineWeeks":null},'
            + '"fit":[{"name":"Coop Test Safi","categoryFit":1,"why":"plates"}]}';
        Test.startTest();
        LocalLinkScoredRanker.Response res = run('ceramic plates');
        Test.stopTest();
        Assert.isTrue(res.success, res.summary);
        Assert.isTrue(res.summary.contains('500/month (no deadline given)'), res.summary);
    }

    @IsTest
    static void returnsNothingForAnEmptyBatch() {
        Assert.areEqual(0, LocalLinkScoredRanker.rank(new List<LocalLinkScoredRanker.Request>()).size());
    }

    // ------------------------------------------------------------ custom weights

    @IsTest
    static void recommendedWeightsAreAppliedAndTheSourceIsShown() {
        LocalLinkScoredRanker.mockCompletion = modelReply('');
        LocalLinkScoredRanker.Request req = new LocalLinkScoredRanker.Request();
        req.buyerRequest = REQUEST;
        req.weightsProfile = 'dickson1966';
        Test.startTest();
        LocalLinkScoredRanker.Response res = LocalLinkScoredRanker.rank(new List<LocalLinkScoredRanker.Request>{ req })[0];
        Test.stopTest();

        Assert.isTrue(res.success, res.summary);
        Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(res.rankingJson);
        Assert.areEqual('dickson1966', parsed.get('weightsProfile'));
        Assert.isTrue(String.valueOf(parsed.get('weightsSource')).contains('Dickson (1966)'));
        Assert.isTrue(res.summary.contains('Weights used (dickson1966): capacity 29%'), res.summary);
    }

    @IsTest
    static void theBuyersOwnWeightsOverrideTheProfile() {
        LocalLinkScoredRanker.mockCompletion = modelReply('');
        LocalLinkScoredRanker.Request req = new LocalLinkScoredRanker.Request();
        req.buyerRequest = REQUEST;
        req.weightsProfile = 'dickson1966';
        req.distanceWeight = 100;
        Test.startTest();
        LocalLinkScoredRanker.Response res = LocalLinkScoredRanker.rank(new List<LocalLinkScoredRanker.Request>{ req })[0];
        Test.stopTest();

        Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(res.rankingJson);
        Assert.areEqual('custom', parsed.get('weightsProfile'));
        Map<String, Object> weights = (Map<String, Object>) parsed.get('weights');
        Assert.areEqual(1.0, (Decimal) weights.get('location'));
        Assert.isTrue(res.summary.contains('distance 100%'), res.summary);
    }

    @IsTest
    static void withoutWeightsTheDefaultScoreIsUnchanged() {
        LocalLinkScoredRanker.mockCompletion = modelReply('');
        Test.startTest();
        LocalLinkScoredRanker.Response res = run(REQUEST);
        Test.stopTest();
        Assert.isTrue(res.summary.contains('match 96/100'), res.summary);
        Assert.isTrue(res.summary.contains('Weights used (default): capacity 35%, fit 30%, verification 20%, distance 15%'), res.summary);
    }
}