/**
 * LocalLink marketing KPIs: audience segments, consent, verification and the outreach journey.
 * Read-only. Counts what is in Salesforce today; says plainly what only the pilot can measure.
 */
public with sharing class LocalLinkSupplierKpis {

    public class Request {
        @InvocableVariable(label='Segment' description='Optional supplier type to focus on: Cooperative, Workshop or SME. Leave empty for all suppliers.')
        public String segment;
    }

    public class Response {
        @InvocableVariable(label='KPI summary' description='Plain-text KPIs: audience by segment, opt-in rate, verified share, approved outreach drafts.')
        public String summary;
        @InvocableVariable(label='KPI JSON' description='The same KPIs as JSON.')
        public String kpiJson;
    }

    public class Segment {
        public String type;
        public Integer profiles = 0;
        public Integer optedIn = 0;
        public Integer documentsChecked = 0;
        public Integer pending = 0;
    }

    public class Kpis {
        public String segmentFilter;
        public Integer profiles = 0;
        public Integer optedIn = 0;
        public Integer documentsChecked = 0;
        public Integer pending = 0;
        public Integer optInRatePct;
        public Integer verifiedSharePct;
        public Integer approvedDrafts30d = 0;
        public Integer suppliersReached30d = 0;
        public Integer sentByPerson30d = 0;
        public List<Segment> segments = new List<Segment>();
    }

    @InvocableMethod(label='Get LocalLink Supplier KPIs'
                     description='Read-only marketing KPIs for LocalLink: supplier audience by segment, opt-in (consent) rate, share with documents checked, and approved outreach drafts in the last 30 days.'
                     category='LocalLink')
    public static List<Response> get(List<Request> requests) {
        List<Response> out = new List<Response>();
        if (requests == null || requests.isEmpty()) return out;
        for (Request r : requests) {
            Kpis k = compute(r == null ? null : r.segment);
            Response res = new Response();
            res.kpiJson = JSON.serialize(k, true);
            res.summary = summarize(k);
            out.add(res);
        }
        return out;
    }

    @TestVisible
    static Kpis compute(String segmentFilter) {
        Kpis k = new Kpis();
        k.segmentFilter = String.isBlank(segmentFilter) ? null : segmentFilter.trim();
        Map<String, Segment> byType = new Map<String, Segment>();
        Set<Id> inScope = new Set<Id>();

        for (Account a : [SELECT Id, Supplier_Type__c, Opted_In__c, Verification_Level__c
                          FROM Account WHERE Supplier_Type__c != null WITH USER_MODE LIMIT 50000]) {
            if (k.segmentFilter != null && !k.segmentFilter.equalsIgnoreCase(a.Supplier_Type__c)) continue;
            inScope.add(a.Id);
            Segment s = byType.get(a.Supplier_Type__c);
            if (s == null) {
                s = new Segment();
                s.type = a.Supplier_Type__c;
                byType.put(s.type, s);
            }
            s.profiles++;
            k.profiles++;
            if (a.Opted_In__c == true) {
                s.optedIn++;
                k.optedIn++;
                if (a.Verification_Level__c == 'Documents checked') { s.documentsChecked++; k.documentsChecked++; }
                if (a.Verification_Level__c == 'Pending') { s.pending++; k.pending++; }
            }
        }
        List<String> types = new List<String>(byType.keySet());
        types.sort();
        for (String t : types) k.segments.add(byType.get(t));
        k.optInRatePct = pct(k.optedIn, k.profiles);
        k.verifiedSharePct = pct(k.documentsChecked, k.optedIn);

        Set<Id> reached = new Set<Id>();
        for (Task t : [SELECT WhatId, Status FROM Task
                       WHERE Subject = :LocalLinkOutreach.SUBJECT AND CreatedDate = LAST_N_DAYS:30
                       AND WhatId IN :inScope WITH USER_MODE LIMIT 50000]) {
            k.approvedDrafts30d++;
            reached.add(t.WhatId);
            if (t.Status == 'Completed') k.sentByPerson30d++;
        }
        k.suppliersReached30d = reached.size();
        return k;
    }

    static Integer pct(Integer part, Integer whole) {
        return whole == null || whole == 0 ? null : (Integer) Math.round(100.0 * part / whole);
    }

    @TestVisible
    static String summarize(Kpis k) {
        if (k.profiles == 0) {
            return 'No supplier profile' + (k.segmentFilter == null ? '' : ' in segment ' + k.segmentFilter) + ' yet.';
        }
        List<String> lines = new List<String>();
        lines.add('Audience' + (k.segmentFilter == null ? '' : ' (' + k.segmentFilter + ')') + ': ' + k.profiles
            + ' supplier profiles, ' + k.optedIn + ' opted in (opt-in rate ' + k.optInRatePct + '%).');
        List<String> segs = new List<String>();
        for (Segment s : k.segments) {
            segs.add(s.type + ' ' + s.profiles + ' (' + s.optedIn + ' opted in, ' + s.documentsChecked + ' documents checked)');
        }
        lines.add('Segments: ' + String.join(segs, '; ') + '.');
        lines.add('Trust: ' + k.documentsChecked + ' of ' + k.optedIn + ' opted-in suppliers have documents checked'
            + (k.verifiedSharePct == null ? '' : ' (' + k.verifiedSharePct + '%)') + ', ' + k.pending + ' pending.');
        lines.add('Journey, last 30 days: ' + k.approvedDrafts30d + ' approved outreach drafts logged for '
            + k.suppliersReached30d + ' suppliers; ' + k.sentByPerson30d + ' marked sent by a person. Nothing is sent automatically.');
        lines.add('Measured only in the pilot: supplier reply rate, quote rate and first-order rate.');
        return String.join(lines, '\n');
    }
}