/**
 * Consent-first outreach journey and marketing KPIs.
 */
@IsTest
private class LocalLinkOutreachTest {

    @TestSetup
    static void setup() {
        insert new List<Account>{
            new Account(Name = 'Coop Test Safi', Opted_In__c = true, Verification_Level__c = 'Documents checked',
                        Supplier_Type__c = 'Cooperative', BillingCity = 'Safi',
                        Description = 'Opted in: Yes (Telegram).'),
            new Account(Name = 'Coop Test Zagora', Opted_In__c = true, Verification_Level__c = 'Pending',
                        Supplier_Type__c = 'Cooperative', BillingCity = 'Zagora', Description = 'Category: Ceramics.'),
            new Account(Name = 'Atelier Test Ourika', Opted_In__c = false, Verification_Level__c = 'Not started',
                        Supplier_Type__c = 'Workshop', BillingCity = 'Ourika')
        };
    }

    static LocalLinkOutreach.Response logDraft(String supplier, Boolean approved) {
        LocalLinkOutreach.Request r = new LocalLinkOutreach.Request();
        r.supplierName = supplier;
        r.messageDraft = 'Bonjour, seriez-vous disponibles pour 400 sets ?';
        r.buyerApproved = approved;
        return LocalLinkOutreach.log(new List<LocalLinkOutreach.Request>{ r })[0];
    }

    @IsTest
    static void logsApprovedDraftForOptedInSupplierWithoutSending() {
        Test.startTest();
        LocalLinkOutreach.Response res = logDraft('Coop Test Safi', true);
        Test.stopTest();
        Assert.isTrue(res.logged, res.result);
        Task t = [SELECT Subject, Status, Description, WhatId FROM Task WHERE Id = :res.taskId];
        Assert.areEqual(LocalLinkOutreach.SUBJECT, t.Subject);
        Assert.areEqual('Not Started', t.Status, 'Logged, not sent');
        Assert.areEqual('Bonjour, seriez-vous disponibles pour 400 sets ?', t.Description);
        Assert.isTrue(res.result.contains('Telegram'));
    }

    @IsTest
    static void refusesSupplierThatHasNotOptedIn() {
        LocalLinkOutreach.Response res = logDraft('Atelier Test Ourika', true);
        Assert.isFalse(res.logged);
        Assert.isTrue(res.result.contains('has not opted in'));
        Assert.areEqual(0, [SELECT COUNT() FROM Task]);
    }

    @IsTest
    static void refusesWithoutBuyerApproval() {
        LocalLinkOutreach.Response res = logDraft('Coop Test Safi', false);
        Assert.isFalse(res.logged);
        Assert.isTrue(res.result.contains('not approved'));
        Assert.areEqual(0, [SELECT COUNT() FROM Task]);
    }

    @IsTest
    static void refusesUnknownSupplierAndEmptyDraft() {
        Assert.isFalse(logDraft('Nobody', true).logged);
        LocalLinkOutreach.Request r = new LocalLinkOutreach.Request();
        r.supplierName = 'Coop Test Safi';
        r.messageDraft = ' ';
        r.buyerApproved = true;
        Assert.isFalse(LocalLinkOutreach.log(new List<LocalLinkOutreach.Request>{ r })[0].logged);
        Assert.areEqual(0, LocalLinkOutreach.log(null).size());
    }

    @IsTest
    static void kpisCountAudienceConsentTrustAndJourney() {
        logDraft('Coop Test Safi', true);
        LocalLinkSupplierKpis.Request r = new LocalLinkSupplierKpis.Request();
        Test.startTest();
        LocalLinkSupplierKpis.Response res = LocalLinkSupplierKpis.get(new List<LocalLinkSupplierKpis.Request>{ r })[0];
        Test.stopTest();
        Assert.isTrue(res.summary.contains('3 supplier profiles, 2 opted in (opt-in rate 67%)'), res.summary);
        Assert.isTrue(res.summary.contains('Cooperative 2 (2 opted in, 1 documents checked)'), res.summary);
        Assert.isTrue(res.summary.contains('1 of 2 opted-in suppliers have documents checked (50%), 1 pending'), res.summary);
        Assert.isTrue(res.summary.contains('1 approved outreach drafts logged for 1 suppliers'), res.summary);
        Assert.isTrue(res.summary.contains('Measured only in the pilot'));
    }

    @IsTest
    static void kpisFilterBySegment() {
        LocalLinkSupplierKpis.Request r = new LocalLinkSupplierKpis.Request();
        r.segment = 'workshop';
        LocalLinkSupplierKpis.Response res = LocalLinkSupplierKpis.get(new List<LocalLinkSupplierKpis.Request>{ r })[0];
        Assert.isTrue(res.summary.startsWith('Audience (workshop): 1 supplier profiles, 0 opted in'), res.summary);
        r.segment = 'SME';
        Assert.areEqual('No supplier profile in segment SME yet.',
            LocalLinkSupplierKpis.get(new List<LocalLinkSupplierKpis.Request>{ r })[0].summary);
    }
}