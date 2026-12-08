/**
 * LocalLink match score: the same design as suplink's matching engine (src/lib/matching.ts).
 *  - Each signal is a component in [0, 1], clamped, so the score stays a percentage.
 *  - rawScore = weighted sum x 100 is used for ordering; matchScore = round(rawScore) is displayed.
 *  - Every match carries its breakdown, reasons and issues, so a buyer can see why it ranks where it does.
 * Pure Apex, no queries and no model call: the same inputs always give the same score.
 * The model only reads the request and judges category fit; the maths, distance and ranking happen here.
 *
 * Weights are configurable per request. Three sources, always shown with the score:
 *  - 'default'     LocalLink starting hypothesis 35/30/20/15 (not tuned on real orders yet).
 *  - 'dickson1966' recommended by the literature: derived from Dickson (1966) mean importance ratings.
 *  - 'equal'       25/25/25/25.
 *  - custom        the buyer's own percentages, rescaled to 100%.
 */
public with sharing class LocalLinkMatchScorer {

    // Starting hypothesis, like suplink's WEIGHTS: not tuned against real orders yet.
    // Order mirrors the agreed ranking rule: coverage, then category fit, then verification, then distance.
    @TestVisible static final Double W_COVERAGE = 0.35;
    @TestVisible static final Double W_FIT = 0.30;
    @TestVisible static final Double W_VERIFICATION = 0.20;
    @TestVisible static final Double W_LOCATION = 0.15;

    // A supplier below this category fit is not shown at all (suplink: MIN_RELEVANCE_THRESHOLD).
    @TestVisible static final Double MIN_FIT = 0.15;
    @TestVisible static final Integer MAX_RESULTS = 5;
    static final Double WEEKS_PER_MONTH = 4.3;

    public class Criteria {
        public String product;
        public Integer quantity;
        public String city;
        public Decimal deadlineWeeks;
        public Weights weights; // optional: null means the LocalLink default
    }

    /** Four weights that always add up to 1, with the profile name and where they come from. */
    public class Weights {
        public Double coverage;
        public Double fit;
        public Double verification;
        public Double location;
        public String profile;
        public String source;
        public String note;
    }

    public class SupplierInput {
        public String name;
        public String city;
        public String verification;
        public String description;
        public Decimal categoryFit;
        public String fitWhy;
    }

    public class Breakdown {
        public Double coverage;
        public Double fit;
        public Double verification;
        public Double location;
    }

    public class Match implements Comparable {
        public String name;
        public Long matchScore;
        public Double rawScore;
        public Breakdown breakdown;
        public String city;
        public String verification;
        public Integer monthlyCapacity;
        public String capacityUnit;
        public Integer capacityByDeadline;
        public String capacityMath;
        public Boolean coversFullQuantity;
        public Integer distanceKm;
        public List<String> reasons = new List<String>();
        public List<String> issues = new List<String>();

        // Order on rawScore, not the rounded score: two suppliers can round to the same
        // percent while one is genuinely the better fit. Name breaks exact ties so the order is stable.
        public Integer compareTo(Object other) {
            Match o = (Match) other;
            if (rawScore != o.rawScore) {
                return rawScore > o.rawScore ? -1 : 1;
            }
            return name.compareTo(o.name);
        }
    }

    public class Allocation {
        public String name;
        public Integer quantity;
        public Allocation(String name, Integer quantity) {
            this.name = name;
            this.quantity = quantity;
        }
    }

    public class Result {
        public Criteria request;
        public List<Match> ranked = new List<Match>();
        public List<Allocation> splitProposal = new List<Allocation>();
        public Integer splitShortfall;
        public Map<String, Double> weights = new Map<String, Double>();
        public String weightsProfile;
        public String weightsSource;
        public String weightsNote;
    }

    // ---------------------------------------------------------------- ranking

    public static Result rank(Criteria rawCriteria, List<SupplierInput> suppliers) {
        Criteria criteria = normalizeCriteria(rawCriteria);
        Result result = new Result();
        result.request = criteria;
        Weights w = criteria.weights == null ? defaultWeights() : criteria.weights;
        result.weights = new Map<String, Double>{
            'coverage' => w.coverage, 'fit' => w.fit, 'verification' => w.verification, 'location' => w.location
        };
        result.weightsProfile = w.profile;
        result.weightsSource = w.source;
        result.weightsNote = w.note;
        List<Match> matches = new List<Match>();
        for (SupplierInput s : suppliers == null ? new List<SupplierInput>() : suppliers) {
            Match m = score(criteria, s);
            if (m.breakdown.fit < MIN_FIT) {
                continue;
            }
            matches.add(m);
        }
        matches.sort();
        for (Integer i = 0; i < matches.size() && i < MAX_RESULTS; i++) {
            result.ranked.add(matches[i]);
        }
        proposeSplit(criteria, matches, result);
        return result;
    }

    /** Impossible values are dropped rather than scored (suplink: normalizeCriteria). */
    @TestVisible
    static Criteria normalizeCriteria(Criteria c) {
        Criteria n = new Criteria();
        if (c == null) {
            return n;
        }
        n.product = c.product;
        n.city = String.isBlank(c.city) ? null : c.city.trim();
        n.quantity = (c.quantity != null && c.quantity >= 1) ? c.quantity : null;
        n.deadlineWeeks = (c.deadlineWeeks != null && c.deadlineWeeks > 0) ? c.deadlineWeeks : null;
        n.weights = c.weights == null ? defaultWeights() : c.weights;
        return n;
    }

    public static Match score(Criteria criteria, SupplierInput s) {
        Match m = new Match();
        m.name = s.name;
        m.city = s.city;
        m.verification = s.verification;

        readCapacity(criteria, s, m);
        m.distanceKm = distanceKm(s.city, criteria.city, s.description);

        Breakdown b = new Breakdown();
        b.coverage = clamp01(coverageScore(criteria, m));
        b.fit = clamp01(s.categoryFit == null ? 0 : s.categoryFit.doubleValue());
        b.verification = clamp01(verificationScore(s.verification));
        b.location = clamp01(locationScore(criteria, m.distanceKm));
        m.breakdown = b;

        Weights w = criteria.weights == null ? defaultWeights() : criteria.weights;
        m.rawScore = (b.coverage * w.coverage
            + b.fit * w.fit
            + b.verification * w.verification
            + b.location * w.location) * 100;
        m.matchScore = Math.roundToLong(m.rawScore);

        buildReasonsAndIssues(criteria, s, m);
        return m;
    }

    // ---------------------------------------------------------------- weights

    // Dickson (1966), "An Analysis of Vendor Selection Systems and Decisions", Journal of Purchasing 2(1):
    // mean importance ratings (0-4) given by 170 US and Canadian purchasing managers to 23 criteria.
    // LocalLink maps four of them to its four signals (the mapping is ours, the ratings are Dickson's):
    //   capacity     <- Production Facilities and Capacity  2.775
    //   category fit <- Technical Capability                2.545
    //   verification <- mean of Financial Position 2.514 and Procedural Compliance 2.488
    //   distance     <- Geographical Location               1.872
    @TestVisible static final Double DICKSON_CAPACITY = 2.775;
    @TestVisible static final Double DICKSON_TECHNICAL = 2.545;
    @TestVisible static final Double DICKSON_FINANCIAL = 2.514;
    @TestVisible static final Double DICKSON_PROCEDURAL = 2.488;
    @TestVisible static final Double DICKSON_LOCATION = 1.872;

    static final String DICKSON_SOURCE = 'Dickson (1966), An Analysis of Vendor Selection Systems and Decisions, '
        + 'Journal of Purchasing 2(1): mean importance ratings from 170 purchasing managers. '
        + 'Mapping chosen by LocalLink: capacity = Production Facilities and Capacity (2.775), '
        + 'fit = Technical Capability (2.545), verification = mean of Financial Position (2.514) and '
        + 'Procedural Compliance (2.488), distance = Geographical Location (1.872), rescaled to 100%.';

    public static Weights defaultWeights() {
        Weights w = new Weights();
        w.coverage = W_COVERAGE;
        w.fit = W_FIT;
        w.verification = W_VERIFICATION;
        w.location = W_LOCATION;
        w.profile = 'default';
        w.source = 'LocalLink starting hypothesis, not tuned on real orders yet';
        return w;
    }

    public static Weights dicksonWeights() {
        return fromRaw(DICKSON_CAPACITY, DICKSON_TECHNICAL, (DICKSON_FINANCIAL + DICKSON_PROCEDURAL) / 2,
            DICKSON_LOCATION, 'dickson1966', DICKSON_SOURCE,
            '1966 North American industrial buyers: a literature reference, not tuned for Moroccan sourcing.');
    }

    public static Weights equalWeights() {
        Double quarter = 25;
        return fromRaw(quarter, quarter, quarter, quarter, 'equal', 'Equal importance for the four signals', null);
    }

    /** Scales four non-negative numbers so they add up to 1. All zero: falls back to the default with a note. */
    static Weights fromRaw(Double c, Double f, Double v, Double l, String profile, String source, String note) {
        Double zero = 0;
        Double cc = Math.max(zero, c);
        Double ff = Math.max(zero, f);
        Double vv = Math.max(zero, v);
        Double ll = Math.max(zero, l);
        Double total = cc + ff + vv + ll;
        if (total <= 0) {
            Weights d = defaultWeights();
            d.note = 'All weights were zero, so the default weights are used.';
            return d;
        }
        Weights w = new Weights();
        w.coverage = cc / total;
        w.fit = ff / total;
        w.verification = vv / total;
        w.location = ll / total;
        w.profile = profile;
        w.source = source;
        w.note = note;
        return w;
    }

    /**
     * The buyer's own percentages. Any number given replaces that signal; signals not given keep their
     * default proportions and share what is left of 100. Everything is rescaled to add up to 100%.
     */
    @TestVisible
    static Weights customWeights(Decimal cap, Decimal fit, Decimal ver, Decimal dist) {
        List<Decimal> given = new List<Decimal>{ cap, fit, ver, dist };
        List<Double> defaults = new List<Double>{ 35, 30, 20, 15 };
        Double sumGiven = 0;
        Double sumDefaultsUnset = 0;
        Integer setCount = 0;
        for (Integer i = 0; i < 4; i++) {
            if (given[i] != null) {
                sumGiven += Math.max((Double) 0, given[i].doubleValue());
                setCount++;
            } else {
                sumDefaultsUnset += defaults[i];
            }
        }
        List<Double> values = new List<Double>();
        Double remaining = Math.max((Double) 0, 100 - sumGiven);
        for (Integer i = 0; i < 4; i++) {
            if (given[i] != null) {
                values.add(Math.max((Double) 0, given[i].doubleValue()));
            } else {
                values.add(sumDefaultsUnset > 0 ? remaining * defaults[i] / sumDefaultsUnset : 0);
            }
        }
        String note = 'Weights set by the buyer and rescaled to 100%.'
            + (setCount < 4 ? ' Signals not mentioned keep their default proportions.' : '');
        return fromRaw(values[0], values[1], values[2], values[3], 'custom', 'Set by the buyer for this request', note);
    }

    /**
     * One entry point for the agent: a named profile, or the buyer's own percentages.
     * Own percentages win when any is given. Unknown profile names fall back to the default, with a note.
     */
    public static Weights resolveWeights(String profile, Decimal cap, Decimal fit, Decimal ver, Decimal dist) {
        if (cap != null || fit != null || ver != null || dist != null) {
            return customWeights(cap, fit, ver, dist);
        }
        String p = profile == null ? '' : normalize(profile).replace(' ', '');
        if (p == '' || p == 'default' || p == 'defaut' || p == 'locallink' || p == 'hypothesis' || p == 'hypothese') {
            return defaultWeights();
        }
        if (p == 'dickson' || p == 'dickson1966' || p == 'recommended' || p == 'recommande' || p == 'recommandes' || p == 'source'
            || p == 'literature' || p == 'litterature') {
            return dicksonWeights();
        }
        if (p == 'equal' || p == 'egal' || p == 'egaux' || p == 'equilibre' || p == 'balanced') {
            return equalWeights();
        }
        Weights d = defaultWeights();
        d.note = 'Unknown weights profile "' + profile + '", so the default weights are used.';
        return d;
    }

    @TestVisible
    static String weightsLine(Weights w) {
        String line = 'Weights used (' + w.profile + '): capacity ' + pct(w.coverage) + ', fit ' + pct(w.fit)
            + ', verification ' + pct(w.verification) + ', distance ' + pct(w.location) + '. Source: ' + w.source + '.';
        if (String.isNotBlank(w.note)) line += ' ' + w.note;
        return line;
    }

    // ------------------------------------------------------------- components

    @TestVisible
    static Double coverageScore(Criteria criteria, Match m) {
        if (criteria.quantity == null) return 0.75;   // nothing to cover: neutral, like suplink's price with no target
        if (m.capacityByDeadline == null) return 0.4; // capacity not stated: cannot promise anything
        return (Double) m.capacityByDeadline / criteria.quantity;
    }

    @TestVisible
    static Double verificationScore(String level) {
        if (level == 'Documents checked') return 1;
        if (level == 'Pending') return 0.5;
        if (level == 'Not started') return 0.2;
        return 0;
    }

    @TestVisible
    static Double locationScore(Criteria criteria, Integer km) {
        if (criteria.city == null) return 0.7; // no city given: same neutral score for everyone
        if (km == null) return 0.5;
        if (km <= 25) return 1;
        Double floor = 0.3;
        Double decayed = 1 - (Double) km / 600;
        return Math.max(floor, decayed);
    }

    static Double clamp01(Double v) {
        Double one = 1;
        Double zero = 0;
        return Math.min(one, Math.max(zero, v));
    }

    // ---------------------------------------------------------- capacity maths

    static final Pattern CAPACITY = Pattern.compile(
        '(?i)capacity:\\s*(?:about\\s+|around\\s+|~\\s*)?([0-9][0-9,]*)\\s+(.*?)\\s+per\\s+month');

    @TestVisible
    static void readCapacity(Criteria criteria, SupplierInput s, Match m) {
        if (String.isBlank(s.description)) return;
        Matcher cap = CAPACITY.matcher(s.description);
        if (!cap.find()) return;
        m.monthlyCapacity = Integer.valueOf(cap.group(1).replace(',', ''));
        m.capacityUnit = cap.group(2);
        if (criteria.deadlineWeeks == null) {
            m.capacityByDeadline = m.monthlyCapacity;
            m.capacityMath = m.monthlyCapacity + '/month (no deadline given)';
        } else {
            m.capacityByDeadline = (Integer) Math.round(m.monthlyCapacity * criteria.deadlineWeeks.doubleValue() / WEEKS_PER_MONTH);
            m.capacityMath = m.monthlyCapacity + '/month x ' + criteria.deadlineWeeks.stripTrailingZeros().toPlainString()
                + ' weeks / 4.3 = ' + m.capacityByDeadline;
        }
        if (criteria.quantity != null) {
            m.coversFullQuantity = m.capacityByDeadline >= criteria.quantity;
        }
    }

    // ---------------------------------------------------------------- distance

    static final Pattern STATED_DISTANCE = Pattern.compile(
        '(?i)distance to ([^:]+):\\s*(?:about\\s+)?([0-9][0-9,]*)\\s*km');

    /**
     * Road distance stated on the supplier profile when it names the buyer's city,
     * otherwise straight-line distance between the two cities. Null when a city is unknown.
     */
    @TestVisible
    static Integer distanceKm(String supplierCity, String buyerCity, String description) {
        if (String.isBlank(supplierCity) || String.isBlank(buyerCity)) return null;
        String fromCity = normalize(supplierCity);
        String toCity = normalize(buyerCity);
        if (fromCity == toCity) return 0;
        if (String.isNotBlank(description)) {
            Matcher d = STATED_DISTANCE.matcher(description);
            while (d.find()) {
                if (normalize(d.group(1)) == toCity) {
                    return Integer.valueOf(d.group(2).replace(',', ''));
                }
            }
        }
        List<Double> a = CITY_COORDS.get(fromCity);
        List<Double> b = CITY_COORDS.get(toCity);
        if (a == null || b == null) return null;
        return (Integer) Math.round(haversineKm(a[0], a[1], b[0], b[1]));
    }

    static Double haversineKm(Double lat1, Double lon1, Double lat2, Double lon2) {
        Double r = 6371;
        Double dLat = (lat2 - lat1) * Math.PI / 180;
        Double dLon = (lon2 - lon1) * Math.PI / 180;
        Double h = Math.sin(dLat / 2) * Math.sin(dLat / 2)
            + Math.cos(lat1 * Math.PI / 180) * Math.cos(lat2 * Math.PI / 180) * Math.sin(dLon / 2) * Math.sin(dLon / 2);
        return 2 * r * Math.atan2(Math.sqrt(h), Math.sqrt(1 - h));
    }

    @TestVisible
    static String normalize(String text) {
        if (text == null) return null;
        String t = text.toLowerCase().trim();
        Map<String, String> accents = new Map<String, String>{
            'é' => 'e', 'è' => 'e', 'ê' => 'e', 'ë' => 'e', 'à' => 'a', 'â' => 'a',
            'î' => 'i', 'ï' => 'i', 'ô' => 'o', 'û' => 'u', 'ù' => 'u', 'ç' => 'c'
        };
        for (String k : accents.keySet()) {
            t = t.replace(k, accents.get(k));
        }
        return t.replaceAll('[^a-z ]', ' ').normalizeSpace();
    }

    // Approximate city centres (lat, lon), the LocalLink version of suplink's CITY_COORDS.
    static final Map<String, List<Double>> CITY_COORDS = new Map<String, List<Double>>{
        'marrakech' => new List<Double>{31.63, -8.01}, 'marrakesh' => new List<Double>{31.63, -8.01},
        'casablanca' => new List<Double>{33.57, -7.59}, 'casa' => new List<Double>{33.57, -7.59},
        'rabat' => new List<Double>{34.02, -6.84}, 'sale' => new List<Double>{34.05, -6.80},
        'fes' => new List<Double>{34.03, -5.00}, 'fez' => new List<Double>{34.03, -5.00},
        'meknes' => new List<Double>{33.90, -5.55}, 'safi' => new List<Double>{32.30, -9.24},
        'essaouira' => new List<Double>{31.51, -9.77}, 'zagora' => new List<Double>{30.33, -5.84},
        'tamegroute' => new List<Double>{30.26, -5.68}, 'azilal' => new List<Double>{31.96, -6.57},
        'ourika' => new List<Double>{31.33, -7.76}, 'agadir' => new List<Double>{30.43, -9.60},
        'tanger' => new List<Double>{35.77, -5.80}, 'tangier' => new List<Double>{35.77, -5.80},
        'tetouan' => new List<Double>{35.57, -5.37}, 'ouarzazate' => new List<Double>{30.92, -6.89},
        'oujda' => new List<Double>{34.68, -1.91}, 'el jadida' => new List<Double>{33.25, -8.51},
        'kenitra' => new List<Double>{34.26, -6.58}, 'tiznit' => new List<Double>{29.70, -9.73},
        'taroudant' => new List<Double>{30.47, -8.88}, 'chefchaouen' => new List<Double>{35.17, -5.27},
        'beni mellal' => new List<Double>{32.34, -6.35}, 'nador' => new List<Double>{35.17, -2.93},
        'settat' => new List<Double>{33.00, -7.62}, 'mohammedia' => new List<Double>{33.69, -7.38},
        'ifrane' => new List<Double>{33.53, -5.11}, 'errachidia' => new List<Double>{31.93, -4.42},
        'tafraout' => new List<Double>{29.72, -8.97}, 'laayoune' => new List<Double>{27.15, -13.20},
        'dakhla' => new List<Double>{23.68, -15.96}
    };

    // ------------------------------------------------------- reasons and issues

    @TestVisible
    static void buildReasonsAndIssues(Criteria criteria, SupplierInput s, Match m) {
        Breakdown b = m.breakdown;
        String product = String.isBlank(criteria.product) ? 'this product' : criteria.product;

        if (b.fit >= 0.9) {
            m.reasons.add('Category matches' + (String.isBlank(s.fitWhy) ? '' : ': ' + s.fitWhy));
        } else if (b.fit >= MIN_FIT) {
            m.issues.add('Related category only - confirm they make ' + product);
        }

        if (criteria.quantity != null) {
            if (m.capacityByDeadline == null) {
                m.issues.add('Monthly capacity not stated on the profile');
            } else if (m.coversFullQuantity == true) {
                m.reasons.add('Can make the full ' + criteria.quantity + ' by the deadline (' + m.capacityByDeadline + ')');
            } else {
                m.issues.add('Covers ' + m.capacityByDeadline + ' of ' + criteria.quantity + ' by the deadline');
            }
            if (criteria.deadlineWeeks == null) {
                m.issues.add('No deadline given - capacity read for one month');
            }
        }

        // Only a supplier a person actually checked earns the trust reason (suplink: isVerified).
        if (s.verification == 'Documents checked') {
            m.reasons.add('Documents checked by a person');
        } else if (s.verification == 'Pending') {
            m.issues.add('Verification pending - check documents before ordering');
        } else {
            m.issues.add('Not verified yet');
        }

        if (criteria.city != null) {
            if (m.distanceKm == null) {
                m.issues.add('Distance to ' + criteria.city + ' unknown');
            } else if (m.distanceKm <= 25) {
                m.reasons.add('Based in or next to ' + criteria.city);
            } else if (m.distanceKm <= 200) {
                m.reasons.add(m.distanceKm + ' km from ' + criteria.city);
            } else {
                m.issues.add(m.distanceKm + ' km from ' + criteria.city + ' - plan transport time');
            }
        }
    }

    // ---------------------------------------------------------- split proposal

    /**
     * Only when no single verified supplier can make the full quantity in time.
     * Fills from verified suppliers first, each in score order, never above its capacity.
     */
    @TestVisible
    static void proposeSplit(Criteria criteria, List<Match> ordered, Result result) {
        if (criteria.quantity == null) return;
        List<Match> verified = new List<Match>();
        List<Match> others = new List<Match>();
        for (Match m : ordered) {
            if (m.breakdown.fit < 0.5 || m.capacityByDeadline == null || m.capacityByDeadline <= 0) continue;
            if (m.verification == 'Documents checked') {
                if (m.coversFullQuantity == true) return; // one verified supplier is enough: no split
                verified.add(m);
            } else {
                others.add(m);
            }
        }
        List<Match> pool = new List<Match>(verified);
        pool.addAll(others);
        Integer remaining = criteria.quantity;
        List<Allocation> parts = new List<Allocation>();
        for (Match m : pool) {
            if (remaining <= 0) break;
            Integer qty = Math.min(remaining, m.capacityByDeadline);
            parts.add(new Allocation(m.name, qty));
            remaining -= qty;
        }
        if (parts.size() > 1 || remaining > 0) {
            result.splitProposal = parts;
        }
        result.splitShortfall = remaining > 0 ? remaining : null;
    }

    // ----------------------------------------------------------------- summary

    public static String summarize(Result r) {
        List<String> lines = new List<String>();
        Integer i = 1;
        for (Match m : r.ranked) {
            String line = i + '. ' + m.name + ' - match ' + m.matchScore + '/100';
            if (m.capacityMath != null) {
                line += ' - ' + m.capacityMath
                    + (m.coversFullQuantity == true ? ' (covers the full quantity)' : m.coversFullQuantity == false ? ' (partial)' : '');
            }
            if (!m.reasons.isEmpty()) line += ' - ' + String.join(m.reasons, '; ');
            if (!m.issues.isEmpty()) line += ' - Risk: ' + String.join(m.issues, '; ');
            line += ' [coverage ' + pct(m.breakdown.coverage) + ', fit ' + pct(m.breakdown.fit)
                + ', verification ' + pct(m.breakdown.verification) + ', distance ' + pct(m.breakdown.location) + ']';
            lines.add(line);
            i++;
        }
        if (!r.splitProposal.isEmpty()) {
            List<String> parts = new List<String>();
            for (Allocation a : r.splitProposal) parts.add(a.name + ': ' + a.quantity);
            lines.add('Split proposal: ' + String.join(parts, ', ')
                + (r.splitShortfall != null ? ' (still short by ' + r.splitShortfall + ')' : ''));
        }
        if (lines.isEmpty()) return 'No suitable opted-in supplier found for this request.';
        Weights w = r.request == null || r.request.weights == null ? defaultWeights() : r.request.weights;
        lines.add(weightsLine(w));
        return String.join(lines, '\n');
    }

    static String pct(Double v) {
        return Math.roundToLong(v * 100) + '%';
    }
}