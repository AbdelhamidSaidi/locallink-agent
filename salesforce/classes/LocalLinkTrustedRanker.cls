/**
 * LocalLink supplier ranking, inside Salesforce.
 * Called by LocalLink Agent as an Agentforce action.
 *  1. Runs the "LocalLink Search Suppliers" Flow, which returns ONLY opted-in suppliers.
 *  2. Ranks them with a Salesforce-managed model through the Models API, so the call passes
 *     through the Einstein Trust Layer (data masking, zero retention, audit trail).
 *  3. Returns the ranking as JSON plus a readable summary for the agent.
 * No external endpoint, no API key.
 */
public with sharing class LocalLinkTrustedRanker {

    @TestVisible static final String MODEL = 'sfdc_ai__DefaultGPT41';

    // Test seams: the Models API cannot be called from a unit test.
    @TestVisible static String mockCompletion;
    @TestVisible static Boolean mockFailure = false;
    @TestVisible static String lastPrompt;
    @TestVisible static Integer modelCalls = 0;

    public class Request {
        @InvocableVariable(label='Buyer request' description='The buyer\'s sourcing request: product, quantity, city and deadline, in the buyer\'s words.' required=true)
        public String buyerRequest;
    }

    public class Response {
        @InvocableVariable(label='Ranking JSON' description='Ranking as JSON: request, ranked suppliers with capacity maths and risks, split proposal.')
        public String rankingJson;
        @InvocableVariable(label='Summary' description='Plain-text ranking the agent can present and translate.')
        public String summary;
        @InvocableVariable(label='Success' description='False when the ranking service could not be reached.')
        public Boolean success;
    }

    @InvocableMethod(label='Rank Local Suppliers'
                     description='Finds opted-in LocalLink suppliers with the LocalLink Search Suppliers flow and ranks them for a sourcing request with a Salesforce-managed model behind the Einstein Trust Layer. Returns capacity maths, verification risks and a split proposal.'
                     category='LocalLink')
    public static List<Response> rank(List<Request> requests) {
        List<Response> results = new List<Response>();
        if (requests == null || requests.isEmpty()) {
            return results;
        }
        // The Flow returns every opted-in supplier; run it once for the whole batch.
        String supplierBlock = searchSuppliers(requests[0].buyerRequest);
        for (Request req : requests) {
            results.add(rankOne(req.buyerRequest, supplierBlock));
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

    private static Response rankOne(String buyerRequest, String supplierBlock) {
        Response res = new Response();
        if (String.isBlank(supplierBlock)) {
            res.success = true;
            res.rankingJson = '{"ranked":[],"splitProposal":[]}';
            res.summary = 'No opted-in supplier is available in LocalLink yet.';
            return res;
        }
        String prompt = SYSTEM_PROMPT
            + '\n\nBUYER REQUEST:\n' + buyerRequest
            + '\n\nOPTED-IN SUPPLIERS (the only allowed suppliers):\n' + supplierBlock;
        try {
            String content = extractJson(callModel(prompt));
            Map<String, Object> ranking = (Map<String, Object>) JSON.deserializeUntyped(content);
            res.success = true;
            res.rankingJson = content;
            res.summary = summarize(ranking);
        } catch (Exception e) {
            return failure(e.getMessage());
        }
        return res;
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

    /** Models may wrap JSON in a code fence or add a sentence around it: keep the outer object only. */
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

    @TestVisible
    static String summarize(Map<String, Object> ranking) {
        List<String> lines = new List<String>();
        List<Object> ranked = (List<Object>) ranking.get('ranked');
        Integer i = 1;
        if (ranked != null) {
            for (Object o : ranked) {
                Map<String, Object> r = (Map<String, Object>) o;
                String line = i + '. ' + r.get('name')
                    + ' — ' + r.get('capacityMath')
                    + (r.get('coversFullQuantity') == true ? ' (covers the full quantity)' : ' (partial)')
                    + ' — ' + r.get('reason');
                if (r.get('risk') != null && String.valueOf(r.get('risk')) != '') {
                    line += ' — Risk: ' + r.get('risk');
                }
                lines.add(line);
                i++;
            }
        }
        List<Object> split = (List<Object>) ranking.get('splitProposal');
        if (split != null && !split.isEmpty()) {
            List<String> parts = new List<String>();
            for (Object o : split) {
                Map<String, Object> s = (Map<String, Object>) o;
                parts.add(s.get('name') + ': ' + s.get('quantity'));
            }
            lines.add('Split proposal: ' + String.join(parts, ', '));
        }
        return lines.isEmpty() ? 'No suitable opted-in supplier found for this request.' : String.join(lines, '\n');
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
    static final String SYSTEM_PROMPT =
        'You are the LocalLink ranking engine for hotel procurement in Morocco. '
        + 'Rank ONLY suppliers from the provided list; never invent suppliers, capacities, prices or contact details. '
        + 'Steps: 1) Extract product, quantity, city and deadline (in weeks) from the buyer request. '
        + '2) Keep suppliers whose category fits the product. '
        + '3) Capacity in Details is per month: capacityByDeadline = monthly capacity x (weeks / 4.3), rounded. '
        + '4) Rank by: can cover the full quantity in time, category fit, verification (Documents checked > Pending > Not started), distance to the buyer city. '
        + '5) Flag Verification = Pending as a risk. '
        + '6) Propose a split only if no single verified supplier covers the full quantity; split quantities must add up to the requested quantity and respect each capacity. '
        + 'Return 3 to 5 suppliers when possible. Respond with JSON only, no other text, exactly in this shape: '
        + '{"request":{"product":"","quantity":0,"city":"","deadlineWeeks":0},'
        + '"ranked":[{"name":"","capacityMath":"500/month x 6 weeks / 4.3 = 698","capacityByDeadline":0,"coversFullQuantity":true,"verification":"","reason":"","risk":""}],'
        + '"splitProposal":[{"name":"","quantity":0}]}';
}