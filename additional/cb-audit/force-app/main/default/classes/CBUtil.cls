/** CBUtil - tiny shared helper. Some objects have an auto-numbered Name (not writeable); others need one. This sets it only where allowed. */
public with sharing class CBUtil {
    public static void nameIfWritable(SObject record, String value) {
        Schema.DescribeFieldResult d = record.getSObjectType().getDescribe().fields.getMap().get('Name').getDescribe();
        if (d.isCreateable() && !d.isAutoNumber()) { record.put('Name', value.left(80)); }
    }
}