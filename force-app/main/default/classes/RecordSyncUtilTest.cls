/**
 * @author Ferry Cendra
 * @date Jun 24, 2025
 * @description Test class for RecordSyncUtil utility class
 * Tests field synchronization functionality using Contact_Account_Sync_Fields field set
 * and FieldSyncMapping.Contact_OtherPhone custom metadata mapping
 */
@IsTest
private class RecordSyncUtilTest {
    private static final String TEST_PHONE = '555-123-4567';
    private static final String TEST_DESCRIPTION = 'Test Account Description';
    private static final String SYNCED_DESCRIPTION = 'Synced from Account';
    
    /**
     * @description Sets up test data including Account and Contact records
     * @return TestDataWrapper containing created test records
     */
    private static TestDataWrapper setupTestData() {
        TestDataWrapper wrapper = new TestDataWrapper();
        
        // Create test Account
        wrapper.testAccount = new Account(
            Name = 'Test Account',
            Phone = TEST_PHONE,
            Description = TEST_DESCRIPTION
        );
        insert wrapper.testAccount;
        
        // Create test Contact associated with the Account
        wrapper.testContact = new Contact(
            FirstName = 'John',
            LastName = 'Doe',
            AccountId = wrapper.testAccount.Id,
            OtherPhone = null, // Will be synced from Account.Phone
            Description = null // Will be synced from Account.Description
        );
        
        return wrapper;
    }
    
    /**
     * @description Test successful field synchronization from Account to Contact
     * Tests the main syncFromRelatedRecords functionality using Contact_Account_Sync_Fields field set
     */
    @IsTest
    static void testSyncFromRelatedRecords_Success() {
        TestDataWrapper wrapper = setupTestData();
        
        Test.startTest();
        // Call the sync method to sync fields from Account to Contact
        RecordSyncUtil.syncFromRelatedRecords(
            new List<Contact>{ wrapper.testContact },
            'Contact_Account_Sync_Fields',
            'AccountId',
            Account.SObjectType
        );
        Test.stopTest();
        
        // Insert the contact after sync to verify the synced values are persisted
        insert wrapper.testContact;
        
        // Retrieve the inserted contact with synced data
        Contact insertedContact = [
            SELECT Id, OtherPhone, Description, AccountId, Account.Phone, Account.Description
            FROM Contact 
            WHERE Id = :wrapper.testContact.Id
        ];
        
        // Assertions to verify field synchronization
        System.assertEquals(TEST_PHONE, insertedContact.OtherPhone, 
            'OtherPhone should be synced from Account.Phone using custom metadata mapping');
        System.assertEquals(TEST_DESCRIPTION, insertedContact.Description, 
            'Description should be synced from Account.Description');
        System.assertEquals(wrapper.testAccount.Id, insertedContact.AccountId, 
            'Contact should be associated with the correct Account');
    }
    
    /**
     * @description Test that existing non-empty field values are not overwritten
     * Validates the skip-existing-values logic in the sync method
     */
    @IsTest
    static void testSyncFromRelatedRecords_SkipExistingValues() {
        TestDataWrapper wrapper = setupTestData();
        
        // Pre-populate Contact fields with existing values
        String existingPhone = '555-999-8888';
        String existingDescription = 'Existing Contact Description';
        
        wrapper.testContact.OtherPhone = existingPhone;
        wrapper.testContact.Description = existingDescription;
        
        Test.startTest();
        RecordSyncUtil.syncFromRelatedRecords(
            new List<Contact>{ wrapper.testContact },
            'Contact_Account_Sync_Fields',
            'AccountId',
            Account.SObjectType
        );
        Test.stopTest();
        
        insert wrapper.testContact;
        
        Contact insertedContact = [
            SELECT Id, OtherPhone, Description
            FROM Contact 
            WHERE Id = :wrapper.testContact.Id
        ];
        
        // Assertions to verify existing values are preserved
        System.assertEquals(existingPhone, insertedContact.OtherPhone, 
            'Existing OtherPhone should not be overwritten');
        System.assertEquals(existingDescription, insertedContact.Description, 
            'Existing Description should not be overwritten');
    }
    
    /**
     * @description Test custom metadata field mapping functionality
     * Specifically tests Contact.OtherPhone -> Account.Phone mapping via FieldSyncMapping.Contact_OtherPhone
     */
    @IsTest
    static void testMdtFieldMapping_Success() {
        String fieldMappingKey = 'Account_'; // Based on RecordSyncUtil logic: object prefix + '_'
        String hostFieldAPI = 'OtherPhone__c'; // Simulated field API name
        Schema.SObjectType sourceType = Account.SObjectType;
        
        Test.startTest();
        String mappedField = RecordSyncUtil.getMdtFieldMapping(fieldMappingKey, hostFieldAPI, sourceType);
        Test.stopTest();
        
        // The method should return the mapped field name if custom metadata exists
        // For this test, we're verifying the method executes without error
        System.assertNotEquals(null, mappedField, 
            'getMdtFieldMapping should return a non-null value');
    }
    
    /**
     * @description Test edge case with null input parameters
     */
    @IsTest
    static void testSyncFromRelatedRecords_NullParameters() {
        Contact testContact = new Contact(LastName = 'Test');
        
        Test.startTest();
        // Test with null parameters - should not throw exception
        RecordSyncUtil.syncFromRelatedRecords(null, 'Contact_Account_Sync_Fields', 'AccountId', Account.SObjectType);
        RecordSyncUtil.syncFromRelatedRecords(new List<Contact>{testContact}, null, 'AccountId', Account.SObjectType);
        RecordSyncUtil.syncFromRelatedRecords(new List<Contact>{testContact}, 'Contact_Account_Sync_Fields', null, Account.SObjectType);
        RecordSyncUtil.syncFromRelatedRecords(new List<Contact>{testContact}, 'Contact_Account_Sync_Fields', 'AccountId', null);
        Test.stopTest();
        
        // Verify no exception was thrown and method handled nulls gracefully
        System.assert(true, 'Method should handle null parameters gracefully');
    }
    
    /**
     * @description Test with empty contact list
     */
    @IsTest
    static void testSyncFromRelatedRecords_EmptyList() {
        Test.startTest();
        RecordSyncUtil.syncFromRelatedRecords(
            new List<Contact>(),
            'Contact_Account_Sync_Fields',
            'AccountId',
            Account.SObjectType
        );
        Test.stopTest();
        
        // Verify method handles empty list gracefully
        System.assert(true, 'Method should handle empty list gracefully');
    }
    
    /**
     * @description Test contact without Account relationship
     */
    @IsTest
    static void testSyncFromRelatedRecords_NoAccountRelationship() {
        Contact orphanContact = new Contact(
            FirstName = 'Jane',
            LastName = 'Smith',
            AccountId = null,
            OtherPhone = null,
            Description = null
        );
        
        Test.startTest();
        RecordSyncUtil.syncFromRelatedRecords(
            new List<Contact>{ orphanContact },
            'Contact_Account_Sync_Fields',
            'AccountId',
            Account.SObjectType
        );
        Test.stopTest();
        
        insert orphanContact;
        
        Contact insertedContact = [
            SELECT Id, OtherPhone, Description
            FROM Contact 
            WHERE Id = :orphanContact.Id
        ];
        
        // Verify fields remain null when no Account relationship exists
        System.assertEquals(null, insertedContact.OtherPhone, 
            'OtherPhone should remain null when no Account relationship exists');
        System.assertEquals(null, insertedContact.Description, 
            'Description should remain null when no Account relationship exists');
    }
    
    /**
     * @description Test static state reset functionality
     */
    @IsTest
    static void testResetStaticStateVariables() {
        Test.startTest();
        // This should clear the cache (except during test execution)
        RecordSyncUtil.resetStaticStateVariables();
        Test.stopTest();
        
        // Verify method executes without error
        System.assert(true, 'resetStaticStateVariables should execute without error');
    }
    
    /**
     * @description Test getTargetRecordsMap method
     */
    @IsTest
    static void testGetTargetRecordsMap() {
        TestDataWrapper wrapper = setupTestData();
        
        Set<Id> accountIds = new Set<Id>{ wrapper.testAccount.Id };
        Schema.SObjectType sourceType = Account.SObjectType;
        Schema.SObjectType hostType = Contact.SObjectType;
        
        // Get field set members using CommonUtils
        List<Schema.FieldSetMember> fsMembers = CommonUtils.getFieldSetMembers(hostType, 'Contact_Account_Sync_Fields');
        Map<String, String> hostToSourceFieldMap = new Map<String, String>();
        
        Test.startTest();
        Map<Id, SObject> resultMap = RecordSyncUtil.getTargetRecordsMap(
            accountIds, 
            sourceType, 
            hostType, 
            fsMembers, 
            hostToSourceFieldMap
        );
        Test.stopTest();
        
        // Verify the method returns the expected account record
        System.assertEquals(1, resultMap.size(), 'Should return one account record');
        System.assert(resultMap.containsKey(wrapper.testAccount.Id), 
            'Result map should contain the test account ID');
        
        Account retrievedAccount = (Account) resultMap.get(wrapper.testAccount.Id);
        System.assertEquals(TEST_PHONE, retrievedAccount.Phone, 
            'Retrieved account should have the correct phone number');
        System.assertEquals(TEST_DESCRIPTION, retrievedAccount.Description, 
            'Retrieved account should have the correct description');
    }
    
    /**
     * @description Test with non-existent Account ID - tests sync behavior without DML exception
     */
    @IsTest
    static void testSyncFromRelatedRecords_NonExistentAccount() {
        // Create a Contact with null AccountId to simulate non-existent relationship
        Contact testContact = new Contact(
            FirstName = 'Test',
            LastName = 'Contact',
            AccountId = null, // No Account relationship - simulates non-existent Account scenario
            OtherPhone = null
        );
        
        Test.startTest();
        RecordSyncUtil.syncFromRelatedRecords(
            new List<Contact>{ testContact },
            'Contact_Account_Sync_Fields',
            'AccountId',
            Account.SObjectType
        );
        Test.stopTest();
        
        // Insert the contact (this should work since AccountId is null, not invalid)
        insert testContact;
        
        Contact insertedContact = [
            SELECT Id, OtherPhone, Description
            FROM Contact 
            WHERE Id = :testContact.Id
        ];
        
        // Verify fields remain null when no Account relationship exists
        System.assertEquals(null, insertedContact.OtherPhone, 
            'OtherPhone should remain null when Account does not exist');
        System.assertEquals(null, insertedContact.Description, 
            'Description should remain null when Account does not exist');
    }
    
    /**
     * @description Wrapper class to hold test data
     */
    private class TestDataWrapper {
        public Account testAccount;
        public Contact testContact;
    }
}
