/**
 * @author Ferry Cendra
 * @date Jun 24, 2025
 * @description Utility class for syncing fields from a related SObject into host records
 * using Field Sets and optional custom metadata mapping (FieldSyncMapping__mdt).
 * Supports before-insert use cases with intra-transaction caching.
 * Generic and reusable across different SObjects.
 * Test Class: RecordSyncUtilTest
 */

public with sharing class RecordSyncUtil {
    /*
     * @description Constant representing the Currency field on Salesforce objects
     */    
    static final String CURRENCY_FIELD = 'CurrencyIsoCode';

    // Intra-transaction cache for source records keyed by their IDs
    public static Map<Id, SObject> sourceRecordsCache = new Map<Id, SObject>();

    /**
     * Copies fields from a list of source SObjects into their host SObjects.
     * This method should be used for Before Insert/Before Update triggers only.
     *
     * @param hostRecords        the list of host records to sync data into (must all be same sObject type)
     * @param sourceFieldSetName the API name of the FieldSet on the host sObject, listing fields to copy
     * @param relationFieldName  the lookup field API name on the host that points to the source record Id
     * @param sourceSObjectType  the Schema.SObjectType of the source object to copy data from
     *
     * @example
     *   // Sync OpportunityLineItem fields into Quote records
     *   RecordSyncUtil.syncFromRelatedRecords(
     *       Trigger.new,
     *       'Quote_Sync_Fields',
     *       'OpportunityLineItemId',
     *       OpportunityLineItem.SObjectType
     *   );
     */
    public static void syncFromRelatedRecords(List<SObject> hostRecords, String sourceFieldSetName, String relationFieldName, Schema.SObjectType sourceSObjectType) {
        // Reset static collections to ensure clean state before processing begins.
        resetStaticStateVariables();

        // Validate input parameters
        if (hostRecords == null || hostRecords.isEmpty()) {
            return;
        }

        if (String.isBlank(sourceFieldSetName) || String.isBlank(relationFieldName) || sourceSObjectType == null) {
            return;
        }

        // Collect unique source record IDs
        Set<Id> sourceIds = new Set<Id>();
        
        // Initialize mapping between host fields and source fields
        Map<String, String> hostToSourceFieldMap = new Map<String, String>();
        Map<Id, SObject> sourceRecordMap = new Map<Id, SObject>();
        
        try {
            // Retrieve the FieldSet members from the host sObject type
            Schema.SObjectType hostSObjectType = hostRecords[0].getSObjectType();
            List<Schema.FieldSetMember> fsMembers = CommonUtils.getFieldSetMembers(hostSObjectType, sourceFieldSetName);
            
            if (fsMembers == null || fsMembers.isEmpty()) {
                return;
            }
            
            // Collect related source record IDs
            for (SObject hostRecord : hostRecords) {
                Id sourceId = (Id) hostRecord.get(relationFieldName);
                if (sourceId != null) {
                    sourceIds.add(sourceId);
                }
            }
            
            if (!sourceIds.isEmpty()) {
                sourceRecordMap = getTargetRecordsMap(sourceIds, sourceSObjectType, hostSObjectType, fsMembers, hostToSourceFieldMap);
                
                // Copy values from source records to host records
                for (SObject hostRecord : hostRecords) {
                    Id sourceId = (Id) hostRecord.get(relationFieldName);
                    
                    if (sourceId == null) {
                        continue; // Skip records without source reference
                    }
                    
                    SObject sourceRecord = sourceRecordMap.get(sourceId);
                    if (sourceRecord == null) {
                        continue; // Skip if source record not found
                    }
                    
                    for (Schema.FieldSetMember fsm : fsMembers) {
                        String hostFieldAPI = fsm.getFieldPath();
                        
                        // Skip if host field already has a non-empty value (except for currency field)
                        // Currency field is always overwritten to support master currency scenarios
                        Object existingHostValue = hostRecord.get(hostFieldAPI);
                        if (existingHostValue != null && hostFieldAPI != CURRENCY_FIELD && 
                            (!(existingHostValue instanceof String) || String.valueOf(existingHostValue).trim() != '')) {
                            continue;
                        }
                        
                        String sourceFieldAPI = hostToSourceFieldMap.containsKey(hostFieldAPI) ? 
                                                hostToSourceFieldMap.get(hostFieldAPI) : hostFieldAPI;
                        
                        Object fieldValue;
                        
                        try {
                            fieldValue = sourceRecord.get(sourceFieldAPI);
                        } catch (Exception e) {
                            fieldValue = null;
                        }
                        
                        hostRecord.put(hostFieldAPI, fieldValue);
                    }
                }
            }
        } catch (Exception e) {
            // Log error but continue processing to avoid breaking trigger execution
            System.debug('Error in syncFromRelatedRecords: ' + e.getMessage());
        }
    }
    
    /**
     * Retrieves the mapped source field API name for a given field, using custom metadata type FieldSyncMapping__mdt.
     * This allows flexible field mapping between different SObject types.
     *
     * @param fieldMappingKey    A key used to look up the field mapping metadata (typically object prefix + field prefix)
     * @param fieldNameAPI       The API name of the field to be mapped
     * @param sourceSObjectType  The source object type to validate against the metadata
     * @return The mapped source field API name if a valid mapping exists; otherwise, returns the original fieldNameAPI
     * 
     * @example
     * String sourceField = RecordSyncUtil.getMdtFieldMapping('Site_Industry', 'Brand__c', Account.SObjectType);
     */
    public static String getMdtFieldMapping(String fieldMappingKey, String fieldNameAPI, Schema.SObjectType sourceSObjectType) {
        // Validate input parameters
        if (String.isBlank(fieldMappingKey) || String.isBlank(fieldNameAPI) || sourceSObjectType == null) {
            return fieldNameAPI;
        }
        
        try {
            // Combine object prefix and field API to form the expected MasterLabel in FieldSyncMapping__mdt
            // Format: [SourceObjectNameWithout__c]_[SourFieldNameWithout__c]
            String fullMappingKey = fieldMappingKey + fieldNameAPI.replace('__c', '');
            
            // Retrieve the custom metadata record for non-twin field (different API name) mapping
            FieldSyncMapping__mdt fsmMdt = FieldSyncMapping__mdt.getInstance(fullMappingKey);
            
            // If metadata exists and the source object matches, update the field name to mapped source field
            if (fsmMdt != null && String.isNotBlank(fsmMdt.SourceField__c) && 
                fsmMdt.SourceObject__c == sourceSObjectType.getDescribe().getName()) {
                return fsmMdt.SourceField__c;
            }
        } catch (Exception e) {
            // Log error but return original field name to maintain functionality
            System.debug('Error in getMdtFieldMapping: ' + e.getMessage());
        }
        
        // Return the (possibly updated) field name
        return fieldNameAPI;
    }
    
    /**
     * Retrieves and caches a map of target SObject records based on a provided set of record IDs.
     * The query dynamically includes fields defined in the provided Field Set, along with the record Id.
     * Uses security enforcement to ensure user has access to the data.
     *
     * @param sourceRecordIds    A set of record IDs to query from the source SObject type
     * @param sourceSObjectType  The SObjectType of the source records to query
     * @param hostSObjectType    The SObjectType of the host records (for field mapping)
     * @param fsMembers          A list of FieldSetMembers representing fields to include in the query
     * @param hostToSourceFieldMap (out) Map of host field API name to source field API name
     * @return A map of SObject records keyed by their IDs, containing the fields from the field set
     */
    public static Map<Id, SObject> getTargetRecordsMap(Set<Id> sourceRecordIds, Schema.SObjectType sourceSObjectType, 
                                                       Schema.SObjectType hostSObjectType, List<Schema.FieldSetMember> fsMembers, 
                                                       Map<String, String> hostToSourceFieldMap) {
        
        // Initialize the result map
        Map<Id, SObject> sourceRecordsMap = new Map<Id, SObject>();
        
        // Validate input parameters
        if (sourceRecordIds == null || sourceRecordIds.isEmpty() || 
            sourceSObjectType == null || fsMembers == null || hostToSourceFieldMap == null) {
            return sourceRecordsMap;
        }
        
        try {
            // Build field list: Id + all mapped source fields
            List<String> sourceFieldAPIList = new List<String>{ 'Id' };

            for (Schema.FieldSetMember fsm : fsMembers) {
                String hostFieldAPI = fsm.getFieldPath();
                String fieldMappingKey = String.valueOf(hostSObjectType).replace('__c', '') + '_';
                
                String sourceFieldAPI = getMdtFieldMapping(fieldMappingKey, hostFieldAPI, sourceSObjectType);
                
                hostToSourceFieldMap.put(hostFieldAPI, sourceFieldAPI);
                
                if (!sourceFieldAPIList.contains(sourceFieldAPI)) {
                    sourceFieldAPIList.add(sourceFieldAPI);
                }
            }

            // Execute the query to get source records
            String queryString = 'SELECT ' + String.join(sourceFieldAPIList, ',') + 
                                ' FROM ' + sourceSObjectType.getDescribe().getName() + 
                                ' WHERE Id IN :sourceRecordIds WITH SECURITY_ENFORCED';
            
            List<SObject> queriedRecords = Database.query(queryString);

            // Build the result map from queried records
            for (SObject record : queriedRecords) {
                sourceRecordsMap.put((Id) record.get('Id'), record);
            }

        } catch (Exception e) {
            // Log error but return empty map to avoid breaking trigger execution
            System.debug('Error in getTargetRecordsMap: ' + e.getMessage());
        }
        
        return sourceRecordsMap;
    }
    
    /**
     * @description Clears the internal state of static collections used for processing.
     * This method resets the cache to ensure clean state between trigger executions.
     * Automatically skips clearing during test execution to maintain test data isolation.
     * 
     * @example
     * resetStaticStateVariables(); // Resets all internal maps and lists before re-processing
     */
    public static void resetStaticStateVariables() {
        if (!Test.isRunningTest()) {
            sourceRecordsCache.clear();
        }
    }
}