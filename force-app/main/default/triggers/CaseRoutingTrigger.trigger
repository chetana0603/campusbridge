trigger CaseRoutingTrigger on Case (before insert, before update) {
    if (Trigger.isInsert) { CaseRouting.beforeInsert(Trigger.new); }
    else { CaseRouting.beforeUpdate(Trigger.new, Trigger.oldMap); }
}