public with sharing class LocalLinkSupplierReplies {
    public class Request {
        @InvocableVariable(label='Hours back' description='How many hours back to look for supplier answers. Default 24.')
        public Integer hoursBack;
    }

    public class Result {
        @InvocableVariable(label='Supplier replies' description='Latest supplier answers received on Telegram: who confirmed, who declined.')
        public String summary;
    }

    @InvocableMethod(
        label='Get Supplier Replies'
        description='Returns the latest answers (confirmed or declined) that suppliers sent on Telegram after a buyer request. After a decline, ask the buyer whether to contact another supplier from the shortlist.'
    )
    public static List<Result> getReplies(List<Request> requests) {
        Integer hours = 24;
        if (requests != null && !requests.isEmpty() && requests[0].hoursBack != null && requests[0].hoursBack > 0) {
            hours = requests[0].hoursBack;
        }
        Datetime since = Datetime.now().addHours(-hours);
        List<String> lines = new List<String>();
        for (Task t : [
            SELECT Subject, Description, What.Name
            FROM Task
            WHERE Subject LIKE 'LocalLink - supplier%' AND CreatedDate >= :since
            WITH USER_MODE
            ORDER BY CreatedDate DESC
            LIMIT 10
        ]) {
            String who = t.What != null ? t.What.Name : 'A supplier';
            if (t.Subject.contains('confirmed')) {
                lines.add(who + ' CONFIRMED (' + t.Description + ')');
            } else {
                lines.add(who + ' DECLINED (' + t.Description + ') - ask the buyer if they want to contact another supplier.');
            }
        }
        Result r = new Result();
        r.summary = lines.isEmpty() ? 'No supplier reply received yet.' : String.join(lines, '\n');
        return new List<Result>{ r };
    }
}