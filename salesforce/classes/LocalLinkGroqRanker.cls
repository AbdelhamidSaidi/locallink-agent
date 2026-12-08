/**
 * LocalLink supplier ranking powered by Groq (OpenAI-compatible chat completions).
 * Called by LocalLink Agent as an Agentforce action.
 *  - Reads ONLY opted-in suppliers (one SOQL query, user mode => sharing + FLS enforced).
 *  - Sends them with the buyer's request to Groq through the Named Credential "Groq_API"
 *    (the API key lives in the External Credential, never in code).
 *  - Returns Groq's ranking as JSON plus a readable summary for the agent.
 */
public with sharing class LocalLinkGroqRanker {

    @TestVisible static final String ENDPOINT = 'callout:Groq_API/openai/v1/chat/completions';
    @TestVisible static final String MODEL = 'openai/gpt-oss-120b';

    public class Request {
        @InvocableVariable(label='Buyer request' description='The buyer\'s sourcing request: product, quantity, city and deadline, in the buyer\'s words.' required=true)
        public String buyerRequest;
    }

    public class Response {
        @InvocableVariable(label='Ranking JSON' description='Groq ranking as JSON: request, ranked suppliers with capacity maths and risks, split proposal.')
        public String rankingJson;
        @InvocableVariable(label='Summary' description='Plain-text ranking the agent can present and translate.')
        public String summary;
        @InvocableVariable(label='Success' description='False when the ranking service could not be reached.')
        public Boolean success;
    }

    @InvocableMethod(label='Rank Local Suppliers (Groq)'
                     description='Ranks opted-in LocalLink suppliers for a sourcing request using Groq AI. Returns capacity maths, verification risks and a split proposal.'
                     category='LocalLink')
    public static List<Response> rank(List<Request> requests) {
        // One query for the whole batch (no SOQL in loops).
        List<Account> suppliers = [
            SELECT Name, Supplier_Type__c, Verification_Level__c, BillingCity, Description
            FROM Account
            WHERE Opted_In__c = true
            WITH USER_MODE
            ORDER BY Name
            LIMIT 500
        ];
        String supplierBlock = buildSupplierBlock(suppliers);

        List<Response> results = new List<Response>();
        for (Request req : requests) {
            results.add(rankOne(req.buyerRequest, supplierBlock, suppliers.isEmpty()));
        }
        return results;
    }

    @TestVisible
    static String buildSupplierBlock(List<Account> suppliers) {
        List<String> lines = new List<String>();
        for (Account a : suppliers) {
            lines.add('- ' + a.Name
                + ' | Type: ' + a.Supplier_Type__c
                + ' | Verification: ' + a.Verification_Level__c
                + ' | City: ' + a.BillingCity
                + ' | Details: ' + (a.Description == null ? '' : a.Description.replaceAll('\\s+', ' ')));
        }
        return String.join(lines, '\n');
    }

    private static Response rankOne(String buyerRequest, String supplierBlock, Boolean noSuppliers) {
        Response res = new Response();
        if (noSuppliers) {
            res.success = true;
            res.rankingJson = '{"ranked":[],"splitProposal":[]}';
            res.summary = 'No opted-in supplier is available in LocalLink yet.';
            return res;
        }

        HttpRequest http = new HttpRequest();
        http.setEndpoint(ENDPOINT);
        http.setMethod('POST');
        http.setHeader('Content-Type', 'application/json');
        http.setTimeout(60000);
        http.setBody(JSON.serialize(new Map<String, Object>{
            'model' => MODEL,
            'temperature' => 0,
            'response_format' => new Map<String, Object>{ 'type' => 'json_object' },
            'messages' => new List<Object>{
                new Map<String, Object>{ 'role' => 'system', 'content' => SYSTEM_PROMPT },
                new Map<String, Object>{ 'role' => 'user', 'content' =>
                    'BUYER REQUEST:\n' + buyerRequest + '\n\nOPTED-IN SUPPLIERS (the only allowed suppliers):\n' + supplierBlock }
            }
        }));

        try {
            HttpResponse out = new Http().send(http);
            if (out.getStatusCode() != 200) {
                return failure('Groq returned HTTP ' + out.getStatusCode() + ': ' + out.getBody().abbreviate(300));
            }
            Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(out.getBody());
            List<Object> choices = (List<Object>) body.get('choices');
            Map<String, Object> message = (Map<String, Object>) ((Map<String, Object>) choices[0]).get('message');
            String content = (String) message.get('content');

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
        + 'Return 3 to 5 suppliers when possible. Respond with JSON only, exactly in this shape: '
        + '{"request":{"product":"","quantity":0,"city":"","deadlineWeeks":0},'
        + '"ranked":[{"name":"","capacityMath":"500/month x 6 weeks / 4.3 = 698","capacityByDeadline":0,"coversFullQuantity":true,"verification":"","reason":"","risk":""}],'
        + '"splitProposal":[{"name":"","quantity":0}]}';
}