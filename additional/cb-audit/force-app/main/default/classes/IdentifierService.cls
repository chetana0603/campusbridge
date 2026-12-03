/**
 * IdentifierService - hands out PRN and SRN serial numbers without duplicates.
 * One Identifier_Sequence__c row per numbering scope. We lock the row (FOR UPDATE), so two
 * people running at the same time can never receive the same number.
 */
public with sharing class IdentifierService {

    public static String prnScope(String campusCode, Integer entryYear) {
        return 'PRN-' + campusCode + '-' + entryYear;
    }

    public static String srnScope(String campusCode, String level, Integer entryYear, String programCode) {
        return 'SRN-' + campusCode + '-' + level + '-' + entryYear + '-' + programCode;
    }

    // Example: campus code + '26' + 5 digits
    public static String formatPrn(String campusCode, Integer entryYear, Integer serial) {
        return campusCode + String.valueOf(entryYear).right(2) + String.valueOf(serial).leftPad(5, '0');
    }

    // Example: campus code + 'UG26' + program code + 3 digits
    public static String formatSrn(String campusCode, String level, Integer entryYear, String programCode, Integer serial) {
        return campusCode + level + String.valueOf(entryYear).right(2) + programCode + String.valueOf(serial).leftPad(3, '0');
    }

    /** Reserves `count` consecutive numbers and returns them (e.g. 11, 12, 13). */
    public static List<Integer> reserve(String scopeKey, Integer count) {
        Identifier_Sequence__c seq = lockSequence(scopeKey);
        Integer last = seq.Last_Number__c == null ? 0 : Integer.valueOf(seq.Last_Number__c);
        List<Integer> numbers = new List<Integer>();
        for (Integer i = 1; i <= count; i++) {
            numbers.add(last + i);
        }
        seq.Last_Number__c = last + count;
        update seq;
        return numbers;
    }

    private static Identifier_Sequence__c lockSequence(String scopeKey) {
        List<Identifier_Sequence__c> rows = [SELECT Id, Last_Number__c FROM Identifier_Sequence__c
                                             WHERE Scope_Key__c = :scopeKey FOR UPDATE];
        if (rows.isEmpty()) {
            try {
                insert new Identifier_Sequence__c(Scope_Key__c = scopeKey, Last_Number__c = 0);
            } catch (DmlException e) {
                // someone else created it a moment ago - fine, we re-read below
            }
            rows = [SELECT Id, Last_Number__c FROM Identifier_Sequence__c WHERE Scope_Key__c = :scopeKey FOR UPDATE];
        }
        return rows[0];
    }
}