trigger ContactTrigger on Contact (before insert) {
    if (Trigger.isBefore && Trigger.isInsert) {
        // Sync fields from related Account records using the field set configuration
        RecordSyncUtil.syncFromRelatedRecords(
            Trigger.new,
            'Contact_Account_Sync_Fields',
            'AccountId',
            Account.SObjectType
        );
    }
}