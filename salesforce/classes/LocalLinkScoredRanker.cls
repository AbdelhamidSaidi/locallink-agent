/**
 * LocalLink supplier ranking with a match score, built like suplink's matching engine.
 *  1. Runs the "LocalLink Search Suppliers" Flow: only opted-in suppliers come back.
 *  2. A Salesforce-managed model, through the Models API and the Einstein Trust Layer, only READS:
 *     it extracts product, quantity, city and deadline, and judges each supplier's category fit.
 *  3. LocalLinkMatchScorer computes the score in Apex: capacity by deadline, verification,
 *     distance, breakdown, reasons, issues and split proposal. Same inputs, same score.
 * Same inputs and outputs as LocalLinkTrustedRanker, so an agent version can switch with one line.
 */
public with sharing class LocalLinkScoredRanker {

    @TestVisible static final String MODEL = 'sfdc_ai__DefaultGPT41';

    @TestVisible static String mockCompletion;
    @TestVisible static Boolean mockFailure = false;
    @TestVisible static String lastPrompt;
    @TestVisible static Integer modelCalls = 0;

    public class Request {
        @InvocableVariable(label='Buyer request' description='The buyer\'s sourcing request: product, quantity, city and deadline, in the buyer\'s words.' required=true)
        public String buyerRequest;
        @InvocableVariable(label='Weights profile' description='Optional. Which weights to use: default (LocalLink hypothesis 35/30/20/15), dickson1966 (recommended by the literature, Dickson 1966) or equal. Leave empty for default.' required=false)
        public String weightsProfile;
        @InvocableVariable(label='Capacity weight %' description='Optional. Buyer\'s own weight in percent for capacity by deadline. Only set when the buyer states it.' required=false)
        public Decimal capacityWeight;
        @InvocableVariable(label='Category fit weight %' description='Optional. Buyer\'s own weight in percent for category fit. Only set when the buyer states it.' required=false)
        public Decimal fitWeight;
        @InvocableVariable(label='Verification weight %' description='Optional. Buyer\'s own weight in percent for verification. Only set when the buyer states it.' required=false)
        public Decimal verificationWeight;
        @InvocableVariable(label='Distance weight %' description='Optional. Buyer\'s own weight in percent for distance. Only set when the buyer states it.' required=false)
        public Decimal distanceWeight;
    }

    public class Response {
        @InvocableVariable(label='Ranking JSON' description='Ranking as JSON: request, ranked suppliers with match score, score breakdown, reasons, issues, capacity maths and split proposal.')
        public String rankingJson;
        @InvocableVariable(label='Summary' description='Plain-text ranking with match scores the agent can present and translate.')
        public String summary;
        @InvocableVariable(label='Success' description='False when the ranking service could not be reached.')
        public Boolean success;
    }

    @InvocableMethod(label='Rank Local Suppliers (match score)'
                     description='Finds opted-in LocalLink suppliers with the LocalLink Search Suppliers flow and gives each a 0-100 match score computed in Salesforce from capacity by deadline, category fit, verification and distance, with reasons, risks and a split proposal. A Salesforce-managed model behind the Einstein Trust Layer only reads the request and judges category fit.'
                     category='LocalLink')
    public static List<Response> rank(List<Request> requests) {
        List<Response> results = new List<Response>();
        if (requests == null || requests.isEmpty()) {
            return results;
        }
        String supplierBlock = searchSuppliers(requests[0].buyerRequest);
        List<Account> suppliers = optedInSuppliersIn(supplierBlock);
        for (Request req : requests) {
            LocalLinkMatchScorer.Weights weights = LocalLinkMatchScorer.resolveWeights(
                req.weightsProfile, req.capacityWeight, req.fitWeight, req.verificationWeight, req.distanceWeight);
            results.add(rankOne(req.buyerRequest, supplierBlock, suppliers, weights));
        }
        return results;
    }

    @TestVisible
    static String searchSuppliers(String buyerRequest) {
        Flow.Interview.LocalLink_Search_Suppliers interview =
            new Flow.Interview.LocalLink_Search_Suppliers(new Map<String, Object>{ 'buyerRequest' => buyerRequest });
        interview.start();
        return (String) interview.getVariableValue('supplierList');
    }

    /** Structured fields for the suppliers the Flow returned. Both gates must agree: Flow output AND opted in. */
    @TestVisible
    static List<Account> optedInSuppliersIn(String supplierBlock) {
        List<Account> kept = new List<Account>();
        if (String.isBlank(supplierBlock)) {
            return kept;
        }
        for (Account a : [SELECT Name, BillingCity, Verification_Level__c, Description
                          FROM Account WHERE Opted_In__c = true WITH USER_MODE ORDER BY Name LIMIT 2000]) {
            if (supplierBlock.contains(a.Name)) {
                kept.add(a);
            }
        }
        return kept;
    }

    private static Response rankOne(String buyerRequest, String supplierBlock, List<Account> suppliers,
                                    LocalLinkMatchScorer.Weights weights) {
        Response res = new Response();
        if (suppliers.isEmpty()) {
            res.success = true;
            res.rankingJson = '{"ranked":[],"splitProposal":[]}';
            res.summary = 'No opted-in supplier is available in LocalLink yet.';
            return res;
        }
        String prompt = EXTRACT_PROMPT
            + '\n\nBUYER REQUEST:\n' + buyerRequest
            + '\n\nOPTED-IN SUPPLIERS (judge fit for each, by exact name):\n' + supplierBlock;
        try {
            Map<String, Object> read = (Map<String, Object>) JSON.deserializeUntyped(extractJson(callModel(prompt)));
            LocalLinkMatchScorer.Criteria criteria = toCriteria((Map<String, Object>) read.get('request'));
            criteria.weights = weights;
            Map<String, Map<String, Object>> fitByName = fitByName((List<Object>) read.get('fit'));

            List<LocalLinkMatchScorer.SupplierInput> inputs = new List<LocalLinkMatchScorer.SupplierInput>();
            for (Account a : suppliers) {
                LocalLinkMatchScorer.SupplierInput s = new LocalLinkMatchScorer.SupplierInput();
                s.name = a.Name;
                s.city = a.BillingCity;
                s.verification = a.Verification_Level__c;
                s.description = a.Description;
                Map<String, Object> fit = fitByName.get(key(a.Name));
                s.categoryFit = fit == null ? 0 : toDecimal(fit.get('categoryFit'));
                s.fitWhy = fit == null ? null : (String) fit.get('why');
                inputs.add(s);
            }
            LocalLinkMatchScorer.Result result = LocalLinkMatchScorer.rank(criteria, inputs);
            res.success = true;
            res.rankingJson = JSON.serialize(result, true);
            res.summary = LocalLinkMatchScorer.summarize(result);
        } catch (Exception e) {
            return failure(e.getMessage());
        }
        return res;
    }

    @TestVisible
    static LocalLinkMatchScorer.Criteria toCriteria(Map<String, Object> r) {
        LocalLinkMatchScorer.Criteria c = new LocalLinkMatchScorer.Criteria();
        if (r == null) return c;
        c.product = (String) r.get('product');
        c.city = (String) r.get('city');
        Decimal q = toDecimal(r.get('quantity'));
        c.quantity = q == null ? null : q.intValue();
        c.deadlineWeeks = toDecimal(r.get('deadlineWeeks'));
        return c;
    }

    static Map<String, Map<String, Object>> fitByName(List<Object> fits) {
        Map<String, Map<String, Object>> out = new Map<String, Map<String, Object>>();
        if (fits == null) return out;
        for (Object o : fits) {
            Map<String, Object> f = (Map<String, Object>) o;
            if (f.get('name') != null) out.put(key((String) f.get('name')), f);
        }
        return out;
    }

    static String key(String name) {
        return name == null ? null : name.trim().toLowerCase();
    }

    @TestVisible
    static Decimal toDecimal(Object o) {
        if (o == null) return null;
        try {
            return Decimal.valueOf(String.valueOf(o));
        } catch (Exception e) {
            return null;
        }
    }

    @TestVisible
    static String callModel(String prompt) {
        lastPrompt = prompt;
        modelCalls++;
        if (Test.isRunningTest()) {
            if (mockFailure) {
                throw new RankingException('model returned HTTP 503');
            }
            return mockCompletion;
        }
        aiplatform.ModelsAPI.createChatGenerations_Request request = new aiplatform.ModelsAPI.createChatGenerations_Request();
        request.modelName = MODEL;
        aiplatform.ModelsAPI_ChatMessageRequest message = new aiplatform.ModelsAPI_ChatMessageRequest();
        message.role = 'user';
        message.content = prompt;
        aiplatform.ModelsAPI_ChatGenerationsRequest body = new aiplatform.ModelsAPI_ChatGenerationsRequest();
        body.messages = new List<aiplatform.ModelsAPI_ChatMessageRequest>{ message };
        request.body = body;
        try {
            aiplatform.ModelsAPI.createChatGenerations_Response response = new aiplatform.ModelsAPI().createChatGenerations(request);
            return response.Code200.generationDetails.generations[0].content;
        } catch (aiplatform.ModelsAPI.createChatGenerations_ResponseException e) {
            throw new RankingException('model returned HTTP ' + e.responseCode);
        }
    }

    @TestVisible
    static String extractJson(String content) {
        if (content == null) {
            throw new RankingException('empty model response');
        }
        Integer first = content.indexOf('{');
        Integer last = content.lastIndexOf('}');
        if (first < 0 || last <= first) {
            throw new RankingException('model response was not JSON');
        }
        return content.substring(first, last + 1);
    }

    private static Response failure(String reason) {
        Response res = new Response();
        res.success = false;
        res.rankingJson = null;
        res.summary = 'Ranking service unavailable (' + reason + ').';
        return res;
    }

    public class RankingException extends Exception {}

    @TestVisible
    static final String EXTRACT_PROMPT =
        'You read procurement requests from Moroccan companies in any sector (goods or services) for LocalLink. You do NOT rank, score, compute capacity or distance: '
        + 'Salesforce does that. Do two things only. '
        + '1) Extract from the buyer request: product, quantity (number of units), city (the delivery city), '
        + 'deadlineWeeks (convert days or months to weeks). Use null for anything not stated; never guess. '
        + '2) For EVERY listed supplier, judge categoryFit for the product or service: 1 = its category supplies exactly this; '
        + '0.5 = related category that could plausibly make it; 0 = unrelated. Add a short why (under 12 words), '
        + 'using only the supplier\'s listed category. Use each supplier\'s exact name as listed. '
        + 'Respond with JSON only, no other text, exactly in this shape: '
        + '{"request":{"product":"","quantity":0,"city":"","deadlineWeeks":0},'
        + '"fit":[{"name":"","categoryFit":1,"why":""}]}';
}