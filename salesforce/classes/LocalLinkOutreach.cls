/**
 * LocalLink outreach journey step, consent first. Called by LocalLink Agent.
 * Logs a buyer-approved draft as a Task on the supplier, ONLY if the supplier has opted in.
 * The Telegram message to the supplier is sent by the integration, not by this class.
 */
public with sharing class LocalLinkOutreach {

    public static final String SUBJECT = 'LocalLink outreach - approved draft (not sent)';

    public class Request {
        @InvocableVariable(label='Supplier name' description='Exact name of the supplier, as shown in the ranking.' required=true)
        public String supplierName;
        @InvocableVariable(label='Message draft' description='The draft the buyer approved, word for word.' required=true)
        public String messageDraft;
        @InvocableVariable(label='Buyer approved' description='True only when the buyer explicitly approved this exact draft in the conversation.' required=true)
        public Boolean buyerApproved;
    }

    public class Response {
        @InvocableVariable(label='Logged' description='True when the approved draft was logged on the supplier.')
        public Boolean logged;
        @InvocableVariable(label='Result' description='What happened, in plain words, for the agent to tell the buyer.')
        public String result;
        @InvocableVariable(label='Task Id' description='Id of the Task holding the approved draft.')
        public Id taskId;
    }

    @InvocableMethod(label='Log Approved Outreach Draft'
                     description='After the buyer explicitly approves a draft message, logs it as a Task on the supplier record, only if the supplier has opted in to LocalLink. Never sends anything.'
                     category='LocalLink')
    public static List<Response> log(List<Request> requests) {
        List<Response> out = new List<Response>();
        if (requests == null || requests.isEmpty()) return out;

        Set<String> names = new Set<String>();
        for (Request r : requests) {
            if (r.supplierName != null) names.add(r.supplierName.trim());
        }
        Map<String, Account> byName = new Map<String, Account>();
        for (Account a : [SELECT Id, Name, Opted_In__c FROM Account
                          WHERE Name IN :names WITH USER_MODE]) {
            byName.put(a.Name.toLowerCase(), a);
        }

        List<Task> tasks = new List<Task>();
        List<Integer> taskIndex = new List<Integer>();
        for (Integer i = 0; i < requests.size(); i++) {
            Request r = requests[i];
            Response res = new Response();
            res.logged = false;
            out.add(res);
            Account a = r.supplierName == null ? null : byName.get(r.supplierName.trim().toLowerCase());
            if (r.buyerApproved != true) {
                res.result = 'Not logged: the buyer has not approved this draft yet. Show the draft and ask for approval first.';
            } else if (String.isBlank(r.messageDraft)) {
                res.result = 'Not logged: the draft is empty.';
            } else if (a == null) {
                res.result = 'Not logged: no supplier named "' + r.supplierName + '" in LocalLink.';
            } else if (a.Opted_In__c != true) {
                res.result = 'Not logged: ' + a.Name + ' has not opted in to LocalLink, so it must not be contacted.';
            } else {
                tasks.add(new Task(
                    WhatId = a.Id,
                    Subject = SUBJECT,
                    Description = r.messageDraft,
                    Status = 'Not Started',
                    Priority = 'Normal',
                    ActivityDate = Date.today()
                ));
                taskIndex.add(i);
                res.result = 'Logged on ' + a.Name + ' as an approved draft. It is sent to the supplier on Telegram, and the supplier reply comes back in Salesforce.';
            }
        }
        if (!tasks.isEmpty()) {
            Database.insert(tasks, AccessLevel.USER_MODE);
            for (Integer j = 0; j < tasks.size(); j++) {
                Response res = out[taskIndex[j]];
                res.logged = true;
                res.taskId = tasks[j].Id;
            }
        }
        return out;
    }
}