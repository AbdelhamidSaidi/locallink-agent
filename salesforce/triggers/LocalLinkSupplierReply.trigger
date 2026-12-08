trigger LocalLinkSupplierReply on Task (after insert) {
    // A supplier answer logged from Telegram (OUI / NON) becomes a clear follow-up task for the buyer.
    List<Task> out = new List<Task>();
    for (Task t : Trigger.new) {
        if (t.Subject != 'LocalLink - message client (Telegram)' || t.WhatId == null || String.isBlank(t.Description)) {
            continue;
        }
        String r = t.Description.trim().toLowerCase();
        Boolean yes = r.startsWith('oui');
        Boolean no = r.startsWith('non');
        if (!yes && !no) {
            continue;
        }
        Task n = new Task();
        n.OwnerId = t.OwnerId;
        n.WhatId = t.WhatId;
        n.Priority = 'High';
        n.Status = 'Not Started';
        n.ActivityDate = Date.today();
        if (yes) {
            n.Subject = 'LocalLink - supplier confirmed';
            n.Description = 'Le fournisseur a confirme sur Telegram : ' + t.Description;
        } else {
            n.Subject = 'LocalLink - supplier declined, choose another supplier';
            n.Description = 'Le fournisseur a refuse sur Telegram : ' + t.Description + '. Retournez dans LocalLink Agent et choisissez un autre fournisseur de la liste.';
        }
        out.add(n);
    }
    if (!out.isEmpty()) {
        try {
            insert out;
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, e.getMessage());
        }
    }
}
