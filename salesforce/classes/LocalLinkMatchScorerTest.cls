/**
 * Match score tests, written like suplink's matching.test.ts: "this supplier should rank above that one".
 * Pure scoring, no data and no model.
 */
@IsTest
private class LocalLinkMatchScorerTest {

    static LocalLinkMatchScorer.Criteria criteria(Integer quantity, String city, Decimal weeks) {
        LocalLinkMatchScorer.Criteria c = new LocalLinkMatchScorer.Criteria();
        c.product = 'handmade ceramic table sets';
        c.quantity = quantity;
        c.city = city;
        c.deadlineWeeks = weeks;
        return c;
    }

    static LocalLinkMatchScorer.SupplierInput supplier(String name, String city, String verification,
                                                        Integer monthly, Decimal fit, String extra) {
        LocalLinkMatchScorer.SupplierInput s = new LocalLinkMatchScorer.SupplierInput();
        s.name = name;
        s.city = city;
        s.verification = verification;
        s.categoryFit = fit;
        s.description = 'Category: Ceramics. Capacity: about ' + monthly + ' sets per month.' + (extra == null ? '' : ' ' + extra);
        return s;
    }

    static List<String> names(LocalLinkMatchScorer.Result r) {
        List<String> out = new List<String>();
        for (LocalLinkMatchScorer.Match m : r.ranked) out.add(m.name);
        return out;
    }

    @IsTest
    static void demoRequestRanksSafiFirstAndNeedsNoSplit() {
        LocalLinkMatchScorer.Result r = LocalLinkMatchScorer.rank(criteria(400, 'Marrakech', 6),
            new List<LocalLinkMatchScorer.SupplierInput>{
                supplier('Safi', 'Safi', 'Documents checked', 500, 1, 'Distance to Marrakech: about 160 km.'),
                supplier('Marrakech', 'Marrakech', 'Documents checked', 250, 1, null),
                supplier('Fes', 'Fès', 'Documents checked', 600, 1, 'Distance to Marrakech: about 530 km.'),
                supplier('Tamegroute', 'Zagora', 'Pending', 150, 1, 'Distance to Marrakech: about 360 km.')
            });
        Assert.areEqual(new List<String>{ 'Safi', 'Marrakech', 'Fes', 'Tamegroute' }, names(r));
        LocalLinkMatchScorer.Match safi = r.ranked[0];
        Assert.areEqual('500/month x 6 weeks / 4.3 = 698', safi.capacityMath);
        Assert.isTrue(safi.coversFullQuantity);
        Assert.areEqual(160, safi.distanceKm, 'The road distance stated on the profile wins');
        Assert.areEqual(96L, safi.matchScore);
        Assert.isTrue(r.splitProposal.isEmpty(), 'A verified supplier covers 400: no split');
    }

    @IsTest
    static void ordersOnRawScoreWhenRoundedScoresTie() {
        LocalLinkMatchScorer.Result r = LocalLinkMatchScorer.rank(criteria(400, 'Marrakech', 6),
            new List<LocalLinkMatchScorer.SupplierInput>{
                supplier('Marrakech', 'Marrakech', 'Documents checked', 250, 1, null),
                supplier('Safi', 'Safi', 'Documents checked', 500, 1, 'Distance to Marrakech: about 160 km.')
            });
        Assert.areEqual(r.ranked[0].matchScore, r.ranked[1].matchScore, 'Both display 96');
        Assert.areEqual('Safi', r.ranked[0].name, 'Safi is genuinely ahead on the unrounded score');
        Assert.isTrue(r.ranked[0].rawScore > r.ranked[1].rawScore);
    }

    @IsTest
    static void everyComponentStaysBetweenZeroAndOne() {
        LocalLinkMatchScorer.Match m = LocalLinkMatchScorer.score(criteria(10, 'Marrakech', 52),
            supplier('Huge', 'Dakhla', 'Documents checked', 100000, 3, null));
        Assert.areEqual((Double) 1, m.breakdown.coverage);
        Assert.areEqual((Double) 1, m.breakdown.fit, 'A fit above 1 from the model is clamped');
        Assert.areEqual((Double) 0.3, m.breakdown.location, 'Far away floors at 0.3, never negative');
        Assert.isTrue(m.matchScore <= 100);
    }

    @IsTest
    static void unrelatedCategoryIsNotShown() {
        LocalLinkMatchScorer.Result r = LocalLinkMatchScorer.rank(criteria(400, 'Marrakech', 6),
            new List<LocalLinkMatchScorer.SupplierInput>{
                supplier('Ceramics', 'Safi', 'Documents checked', 500, 1, null),
                supplier('Argan oil', 'Essaouira', 'Documents checked', 2000, 0, null)
            });
        Assert.areEqual(new List<String>{ 'Ceramics' }, names(r));
    }

    @IsTest
    static void verifiedSupplierBeatsPendingOneWithSameCapacityAndPlace() {
        LocalLinkMatchScorer.Result r = LocalLinkMatchScorer.rank(criteria(100, 'Safi', 4),
            new List<LocalLinkMatchScorer.SupplierInput>{
                supplier('Pending', 'Safi', 'Pending', 300, 1, null),
                supplier('Checked', 'Safi', 'Documents checked', 300, 1, null)
            });
        Assert.areEqual('Checked', r.ranked[0].name);
        Assert.isTrue(String.join(r.ranked[1].issues, ' ').contains('pending'));
        Assert.isFalse(String.join(r.ranked[1].reasons, ' ').contains('Documents checked'),
            'Only a supplier a person checked gets the trust reason');
    }

    @IsTest
    static void supplierThatCoversBeatsCloserOneThatCannot() {
        LocalLinkMatchScorer.Result r = LocalLinkMatchScorer.rank(criteria(400, 'Marrakech', 4),
            new List<LocalLinkMatchScorer.SupplierInput>{
                supplier('Next door, small', 'Marrakech', 'Documents checked', 100, 1, null),
                supplier('Further, big', 'Safi', 'Documents checked', 600, 1, null)
            });
        Assert.areEqual('Further, big', r.ranked[0].name);
        Assert.isTrue(String.join(r.ranked[1].issues, ' ').contains('Covers 93 of 400'));
    }

    @IsTest
    static void proposesVerifiedFirstSplitWhenNobodyCoversAlone() {
        LocalLinkMatchScorer.Result r = LocalLinkMatchScorer.rank(criteria(400, 'Marrakech', 4.3),
            new List<LocalLinkMatchScorer.SupplierInput>{
                supplier('Pending big', 'Marrakech', 'Pending', 350, 1, null),
                supplier('Checked A', 'Marrakech', 'Documents checked', 250, 1, null),
                supplier('Checked B', 'Safi', 'Documents checked', 100, 1, null)
            });
        Assert.areEqual(3, r.splitProposal.size());
        Assert.areEqual('Checked A', r.splitProposal[0].name);
        Assert.areEqual(250, r.splitProposal[0].quantity);
        Assert.areEqual(100, r.splitProposal[1].quantity);
        Assert.areEqual('Pending big', r.splitProposal[2].name);
        Assert.areEqual(50, r.splitProposal[2].quantity, 'Split adds up to exactly 400');
        Assert.isNull(r.splitShortfall);
    }

    @IsTest
    static void reportsShortfallWhenEvenCombinedCapacityIsTooSmall() {
        LocalLinkMatchScorer.Result r = LocalLinkMatchScorer.rank(criteria(1000, 'Marrakech', 4.3),
            new List<LocalLinkMatchScorer.SupplierInput>{
                supplier('A', 'Marrakech', 'Documents checked', 300, 1, null),
                supplier('B', 'Safi', 'Documents checked', 200, 1, null)
            });
        Assert.areEqual(500, r.splitShortfall);
        Assert.isTrue(LocalLinkMatchScorer.summarize(r).contains('still short by 500'));
    }

    @IsTest
    static void impossibleValuesAreDroppedNotScored() {
        LocalLinkMatchScorer.Match m = LocalLinkMatchScorer.score(
            LocalLinkMatchScorer.normalizeCriteria(criteria(-5, '  ', -2)),
            supplier('X', 'Safi', 'Documents checked', 500, 1, null));
        Assert.areEqual((Double) 0.75, m.breakdown.coverage, 'No valid quantity: neutral coverage');
        Assert.areEqual((Double) 0.7, m.breakdown.location, 'No city: same neutral location for everyone');
        Assert.areEqual('500/month (no deadline given)', m.capacityMath);
    }

    @IsTest
    static void missingCapacityIsAnIssueNotAGuess() {
        LocalLinkMatchScorer.SupplierInput s = supplier('No capacity', 'Safi', 'Documents checked', 1, 1, null);
        s.description = 'Category: Ceramics.';
        LocalLinkMatchScorer.Match m = LocalLinkMatchScorer.score(criteria(400, 'Safi', 6), s);
        Assert.isNull(m.capacityByDeadline);
        Assert.areEqual((Double) 0.4, m.breakdown.coverage);
        Assert.isTrue(String.join(m.issues, ' ').contains('capacity not stated'));
    }

    @IsTest
    static void readsThousandsAndUnitsFromTheProfile() {
        LocalLinkMatchScorer.SupplierInput s = supplier('Oil', 'Meknès', 'Documents checked', 1, 1, null);
        s.description = 'Category: Olive oil. Capacity: about 3,000 litres per month.';
        LocalLinkMatchScorer.Match m = LocalLinkMatchScorer.score(criteria(1000, 'Marrakech', 2), s);
        Assert.areEqual(3000, m.monthlyCapacity);
        Assert.areEqual('litres', m.capacityUnit);
        Assert.isNotNull(m.distanceKm, 'Falls back to straight-line distance between known cities');
    }

    @IsTest
    static void normalizesAccentsInCityNames() {
        Assert.areEqual('fes', LocalLinkMatchScorer.normalize('Fès'));
        Assert.areEqual(0, LocalLinkMatchScorer.distanceKm('Salé', 'sale', null));
        Assert.isNull(LocalLinkMatchScorer.distanceKm('Unknown town', 'Marrakech', null));
    }

    // ------------------------------------------------------------ custom weights

    static Boolean near(Decimal a, Decimal b) {
        return Math.abs(a - b) < 0.001;
    }

    @IsTest
    static void defaultWeightsAreTheDocumentedHypothesis() {
        LocalLinkMatchScorer.Weights w = LocalLinkMatchScorer.resolveWeights(null, null, null, null, null);
        Assert.areEqual('default', w.profile);
        Assert.isTrue(near(w.coverage, 0.35) && near(w.fit, 0.30) && near(w.verification, 0.20) && near(w.location, 0.15));
        Assert.isTrue(w.source.contains('hypothesis'), 'The default says plainly that it is a hypothesis');
    }

    @IsTest
    static void recommendedWeightsComeFromDicksonRatings() {
        LocalLinkMatchScorer.Weights w = LocalLinkMatchScorer.resolveWeights('Recommand\u00e9', null, null, null, null);
        Assert.areEqual('dickson1966', w.profile);
        Assert.isTrue(near(w.coverage + w.fit + w.verification + w.location, 1));
        Assert.areEqual(29L, Math.roundToLong(w.coverage * 100));
        Assert.areEqual(26L, Math.roundToLong(w.fit * 100));
        Assert.areEqual(26L, Math.roundToLong(w.verification * 100));
        Assert.areEqual(19L, Math.roundToLong(w.location * 100));
        Assert.isTrue(w.source.contains('Dickson (1966)') && w.source.contains('Journal of Purchasing'));
        Assert.isTrue(w.source.contains('2.775') && w.source.contains('1.872'), 'The source shows the ratings it was built from');
        Assert.isNotNull(w.note, 'The limits of the source are stated');
        Assert.areEqual('dickson1966', LocalLinkMatchScorer.resolveWeights('Dickson 1966', null, null, null, null).profile);
        Assert.areEqual('equal', LocalLinkMatchScorer.resolveWeights('egal', null, null, null, null).profile);
    }

    @IsTest
    static void customWeightsAreRescaledToOneHundredPercent() {
        LocalLinkMatchScorer.Weights w = LocalLinkMatchScorer.resolveWeights(null, 60, 60, 60, 60);
        Assert.areEqual('custom', w.profile);
        Assert.isTrue(near(w.coverage, 0.25) && near(w.fit, 0.25) && near(w.verification, 0.25) && near(w.location, 0.25));
        LocalLinkMatchScorer.Weights half = LocalLinkMatchScorer.resolveWeights(null, 50, 50, 0, 0);
        Assert.isTrue(near(half.coverage, 0.5) && near(half.fit, 0.5) && near(half.verification, 0) && near(half.location, 0));
    }

    @IsTest
    static void signalsTheBuyerDoesNotMentionKeepTheirDefaultProportions() {
        LocalLinkMatchScorer.Weights w = LocalLinkMatchScorer.resolveWeights(null, null, null, null, 40);
        Assert.isTrue(near(w.location, 0.40));
        Assert.isTrue(near(w.coverage, 0.35 / 0.85 * 0.60), 'The other 60% is shared 35:30:20');
        Assert.isTrue(near(w.coverage + w.fit + w.verification + w.location, 1));
        Assert.isTrue(w.note.contains('default proportions'));
    }

    @IsTest
    static void badWeightsNeverBreakTheScore() {
        LocalLinkMatchScorer.Weights allZero = LocalLinkMatchScorer.resolveWeights(null, 0, 0, 0, 0);
        Assert.areEqual('default', allZero.profile);
        Assert.isTrue(allZero.note.contains('zero'));
        LocalLinkMatchScorer.Weights negative = LocalLinkMatchScorer.resolveWeights(null, -10, 50, null, null);
        Assert.isTrue(near(negative.coverage, 0), 'A negative weight counts as zero');
        Assert.isTrue(near(negative.coverage + negative.fit + negative.verification + negative.location, 1));
        LocalLinkMatchScorer.Weights unknown = LocalLinkMatchScorer.resolveWeights('banana', null, null, null, null);
        Assert.areEqual('default', unknown.profile);
        Assert.isTrue(unknown.note.contains('Unknown weights profile'));
    }

    @IsTest
    static void theBuyersWeightsChangeTheRanking() {
        List<LocalLinkMatchScorer.SupplierInput> pool = new List<LocalLinkMatchScorer.SupplierInput>{
            supplier('Safi', 'Safi', 'Documents checked', 500, 1, 'Distance to Marrakech: about 160 km.'),
            supplier('Near', 'Marrakech', 'Pending', 250, 1, null)
        };
        LocalLinkMatchScorer.Result byDefault = LocalLinkMatchScorer.rank(criteria(400, 'Marrakech', 6), pool);
        Assert.areEqual('Safi', byDefault.ranked[0].name, 'Verified and covering wins with the default weights');

        LocalLinkMatchScorer.Criteria nearOnly = criteria(400, 'Marrakech', 6);
        nearOnly.weights = LocalLinkMatchScorer.resolveWeights(null, null, null, null, 100);
        LocalLinkMatchScorer.Result byDistance = LocalLinkMatchScorer.rank(nearOnly, pool);
        Assert.areEqual('Near', byDistance.ranked[0].name, 'Distance only: the nearest supplier wins');
        Assert.areEqual('custom', byDistance.weightsProfile);
        Assert.isTrue(near(byDistance.weights.get('location'), 1));
    }

    @IsTest
    static void everyScoreShowsWhichWeightsAndWhichSourceItUsed() {
        LocalLinkMatchScorer.Criteria c = criteria(400, 'Marrakech', 6);
        c.weights = LocalLinkMatchScorer.dicksonWeights();
        LocalLinkMatchScorer.Result r = LocalLinkMatchScorer.rank(c, new List<LocalLinkMatchScorer.SupplierInput>{
            supplier('Safi', 'Safi', 'Documents checked', 500, 1, 'Distance to Marrakech: about 160 km.')
        });
        String text = LocalLinkMatchScorer.summarize(r);
        Assert.isTrue(text.contains('Weights used (dickson1966): capacity 29%, fit 26%, verification 26%, distance 19%'), text);
        Assert.isTrue(text.contains('Source: Dickson (1966)'), text);
        Assert.areEqual('dickson1966', r.weightsProfile);
    }
}