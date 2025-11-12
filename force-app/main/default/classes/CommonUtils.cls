/**
 * @description Utility class containing common helper methods for Salesforce development.
 * This class provides reusable static methods for various operations.
 * 
 * @author Ferry Cendra
 * @date Jun 24, 2025
 */
public with sharing class CommonUtils {
    
    /**
     * Retrieves the list of FieldSetMember objects for a given field set and SObject type.
     * This is a utility method to safely access field set definitions with proper error handling.
     *
     * @param sobjectType       The Schema.SObjectType of the object (e.g., Account.sObjectType)
     * @param fieldSetAPIName   The API name of the field set defined on that object
     * @return A List of Schema.FieldSetMember representing each field in the specified field set,
     *         or an empty list if the field set doesn't exist or parameters are invalid
     * @example
     * // Get all fields from Account_FieldSet
     * List<Schema.FieldSetMember> members = CommonUtils.getFieldSetMembers(Account.sObjectType, 'Account_FieldSet');
     * 
     * // Safely handle non-existent field set
     * List<Schema.FieldSetMember> safeMembers = CommonUtils.getFieldSetMembers(Account.sObjectType, 'NonExistent_FieldSet');
     * // Returns empty list instead of throwing exception
     */
    public static List<Schema.FieldSetMember> getFieldSetMembers(Schema.SObjectType sobjectType, String fieldSetAPIName) {
        // Initialize output list to store field set members
        List<Schema.FieldSetMember> members = new List<Schema.FieldSetMember>();
        
        // Validate input parameters
        if (sobjectType == null || String.isBlank(fieldSetAPIName)) {
            return members;
        }
        
        try {
            // Get the SObject description
            Schema.DescribeSObjectResult describeResult = sobjectType.getDescribe();
            
            // Retrieve the map of all field sets for this SObject
            Map<String, Schema.FieldSet> fieldSetMap = describeResult.fieldSets.getMap();
            
            // Check if the specified field set exists
            if (fieldSetMap != null && fieldSetMap.containsKey(fieldSetAPIName)) {
                Schema.FieldSet targetFieldSet = fieldSetMap.get(fieldSetAPIName);
                if (targetFieldSet != null) {
                    members = targetFieldSet.getFields();
                }
            }
        } catch (Exception e) {
            // Log error but return empty list to maintain functionality
            System.debug('Error accessing field set "' + fieldSetAPIName + '": ' + e.getMessage());
        }
        
        return members;
    }
}