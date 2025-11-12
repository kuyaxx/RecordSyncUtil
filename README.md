# RecordSyncUtil

A reusable Salesforce utility for synchronizing fields from related SObjects using Field Sets and custom metadata mapping. This framework provides a flexible, configurable solution for data synchronization across related records without requiring custom development for each use case.

## Features

### 🚀 Core Functionality
- **Configurable Field Sync**: Uses Salesforce Field Sets to define which fields to synchronize
- **Custom Metadata Support**: Optional custom metadata for mapping non-twin fields (different API names)
- **Twin Field Support**: Automatic mapping for fields with identical API names (no custom metadata needed)
- **Security Enforced**: Uses `WITH SECURITY_ENFORCED` for SOQL queries
- **Error Resilient**: Graceful error handling that doesn't break trigger execution
- **Performance Optimized**: Intra-transaction caching and bulk processing

### 🎯 Framework Benefits
- **Reusable**: Works across different SObject types and relationships
- **Configurable**: No code changes needed for different field mappings
- **Best Practices**: Follows Salesforce governor limits and security guidelines
- **Production Ready**: Comprehensive error handling and logging

## Installation

### Prerequisites
- Salesforce API Version 60.0+ (Winter '25)
- Apex compilation enabled
- Field Sets support enabled

### Deployment Methods

#### 1. Salesforce DX (Recommended)
```bash
# Clone the repository
git clone https://github.com/your-org/RecordSyncUtil.git
cd RecordSyncUtil

# Deploy to your org
sfdx force:source:deploy -p force-app

# Run tests
sfdx force:apex:test:run -n "RecordSyncUtilTest" -r human
```

#### 2. Change Sets
1. Create a new change set in your Salesforce org
2. Add all components from the `force-app/main/default/` directory
3. Deploy to target org

#### 3. VS Code Deployment
1. Open the project in Visual Studio Code
2. Right-click on `force-app` folder
3. Select "Deploy Source to Org"

## Configuration

### 1. Field Set Configuration

Create a Field Set on the host object (the object receiving data):

```xml
<!-- Example: Contact_Account_Sync_Fields.fieldSet-meta.xml -->
<?xml version="1.0" encoding="UTF-8"?>
<FieldSet xmlns="http://soap.sforce.com/2006/04/metadata">
    <fullName>Contact_Account_Sync_Fields</fullName>
    <label>Account Sync Fields</label>
    <displayedFields>
        <field>OtherPhone</field>
        <isFieldManaged>false</isFieldManaged>
        <isRequired>false</isRequired>
    </displayedFields>
    <displayedFields>
        <field>Description</field>
        <isFieldManaged>false</isFieldManaged>
        <isRequired>false</isRequired>
    </displayedFields>
</FieldSet>
```

### 2. Custom Metadata Configuration (For Non-Twin Fields)

For fields with different API names, create Custom Metadata records:

```xml
<!-- Example: FieldSyncMapping.Contact_OtherPhone.md-meta.xml -->
<?xml version="1.0" encoding="UTF-8"?>
<CustomMetadata xmlns="http://soap.sforce.com/2006/04/metadata">
    <label>Contact_OtherPhone</label>
    <values>
        <field>SourceField__c</field>
        <value>Phone</value>
    </values>
    <values>
        <field>SourceObject__c</field>
        <value>Account</value>
    </values>
</CustomMetadata>
```

### 3. Trigger Implementation

```apex
// ContactTrigger.trigger
trigger ContactTrigger on Contact (before insert) {
    if (Trigger.isBefore && Trigger.isInsert) {
        RecordSyncUtil.syncFromRelatedRecords(
            Trigger.new,
            'Contact_Account_Sync_Fields',
            'AccountId',
            Account.SObjectType
        );
    }
}
```

## Usage Examples

### Basic Synchronization (Before Insert)

```apex
// Sync Account fields to Contact records
List<Contact> newContacts = [SELECT Id, AccountId FROM Contact WHERE AccountId != null];
RecordSyncUtil.syncFromRelatedRecords(
    newContacts,
    'Contact_Account_Sync_Fields',
    'AccountId',
    Account.SObjectType
);
```

### Before Update Synchronization

```apex
trigger OpportunityLineItemTrigger on OpportunityLineItem (before update) {
    if (Trigger.isBefore && Trigger.isUpdate) {
        RecordSyncUtil.syncFromRelatedRecords(
            Trigger.new,
            'OpportunityLineItem_QuoteLineItem_Sync_Fields',
            'QuoteLineItemId',
            QuoteLineItem.SObjectType
        );
    }
}
```

### Custom Metadata Mapping

```apex
// This will automatically map:
// Contact.OtherPhone -> Account.Phone (via FieldSyncMapping.Contact_OtherPhone)
// Contact.Description -> Account.Description (twin field, no mapping needed)
RecordSyncUtil.syncFromRelatedRecords(
    contacts,
    'Contact_Account_Sync_Fields',
    'AccountId',
    Account.SObjectType
);
```

## Architecture

### Core Components

1. **RecordSyncUtil.cls**: Main utility class with synchronization logic
2. **CommonUtils.cls**: Helper methods for field set access
3. **FieldSyncMapping__mdt**: Custom metadata for field mappings
4. **ContactTrigger**: Sample trigger implementation

### Data Flow

```
Host Records (Trigger.new)
    ↓
Field Set: Contact_Account_Sync_Fields
    ↓
Custom Metadata: FieldSyncMapping.Contact_OtherPhone (optional)
    ↓
Source Query: SELECT Phone, Description FROM Account WHERE Id IN (...)
    ↓
Field Mapping & Sync
    ↓
Populated Host Records
```

### Field Mapping Logic

| Host Field | Source Field | Mapping Method |
|------------|--------------|----------------|
| `Contact.OtherPhone` | `Account.Phone` | Custom Metadata |
| `Contact.Description` | `Account.Description` | Twin Field |
| `Contact.Email` | `Account.PrimaryContact.Email` | Custom Metadata |

## Field Mapping Types

### 1. Twin Fields (Same API Name)
No custom metadata needed - automatically maps fields with identical names:

```apex
// Contact.Description -> Account.Description (automatic)
RecordSyncUtil.syncFromRelatedRecords(
    contacts, 'Contact_Account_Sync_Fields', 'AccountId', Account.SObjectType
);
```

### 2. Non-Twin Fields (Different API Name)
Requires custom metadata for mapping:

```apex
// Custom Metadata Record: FieldSyncMapping.Contact_OtherPhone
// Maps: Contact.OtherPhone -> Account.Phone
RecordSyncUtil.syncFromRelatedRecords(
    contacts, 'Contact_Account_Sync_Fields', 'AccountId', Account.SObjectType
);
```

## API Reference

### RecordSyncUtil.syncFromRelatedRecords()

```apex
/**
 * Copies fields from source SObjects into host SObjects
 * @param hostRecords List of host records to sync data into
 * @param sourceFieldSetName API name of FieldSet on host SObject
 * @param relationFieldName Lookup field API name on host pointing to source
 * @param sourceSObjectType Schema.SObjectType of source object
 */
public static void syncFromRelatedRecords(
    List<SObject> hostRecords,
    String sourceFieldSetName,
    String relationFieldName,
    Schema.SObjectType sourceSObjectType
)
```

### RecordSyncUtil.getMdtFieldMapping()

```apex
/**
 * Retrieves mapped source field API name using custom metadata
 * @param fieldMappingKey Key for metadata lookup
 * @param fieldNameAPI Original field API name
 * @param sourceSObjectType Source object type for validation
 * @return Mapped source field API name
 */
public static String getMdtFieldMapping(
    String fieldMappingKey,
    String fieldNameAPI,
    Schema.SObjectType sourceSObjectType
)
```

## Best Practices

### Performance Optimization
- Use before triggers for synchronous processing
- Limit field set size to essential fields only
- Consider using static cache for frequently accessed data
- Batch process large record sets

### Security Considerations
- Always use `WITH SECURITY_ENFORCED` in queries
- Validate field accessibility before sync operations
- Implement proper sharing rules
- Use `with sharing` keyword in utility classes

### Error Handling
- Framework includes comprehensive error handling
- Non-fatal errors logged but don't break execution
- Null parameter validation for all public methods
- Graceful handling of missing relationships

## Testing

### Running Tests

```bash
# Using Salesforce DX
sfdx force:apex:test:run -n "RecordSyncUtilTest" -r human

# Using Salesforce CLI
sf apex run test -n RecordSyncUtilTest -c
```

### Test Coverage
The framework includes comprehensive test coverage:

- ✅ Successful field synchronization
- ✅ Existing value preservation
- ✅ Custom metadata field mapping
- ✅ Null parameter handling
- ✅ Empty list handling
- ✅ Missing relationship handling
- ✅ Static state reset functionality

### Creating Custom Tests

```apex
@IsTest
static void testCustomFieldMapping() {
    // Create test data
    Account testAccount = new Account(Name = 'Test Account', Phone = '555-1234');
    insert testAccount;
    
    Contact testContact = new Contact(
        LastName = 'Test',
        AccountId = testAccount.Id
    );
    
    // Execute sync
    Test.startTest();
    RecordSyncUtil.syncFromRelatedRecords(
        new List<Contact>{ testContact },
        'Contact_Account_Sync_Fields',
        'AccountId',
        Account.SObjectType
    );
    Test.stopTest();
    
    // Verify results
    System.assertEquals('555-1234', testContact.OtherPhone);
}
```

## Common Use Cases

### 1. Contact-Account Synchronization
```apex
// Sync Account phone and description to Contact
trigger ContactSyncTrigger on Contact (before insert, before update) {
    if (Trigger.isBefore && (Trigger.isInsert || Trigger.isUpdate)) {
        RecordSyncUtil.syncFromRelatedRecords(
            Trigger.new,
            'Contact_Account_Sync_Fields',
            'AccountId',
            Account.SObjectType
        );
    }
}
```

### 2. Quote-Opportunity Synchronization
```apex
// Sync Opportunity details to Quote
trigger QuoteOpportunityTrigger on Quote (before insert) {
    if (Trigger.isBefore && Trigger.isInsert) {
        RecordSyncUtil.syncFromRelatedRecords(
            Trigger.new,
            'Quote_Opportunity_Sync_Fields',
            'OpportunityId',
            Opportunity.SObjectType
        );
    }
}
```

### 3. Custom Object Synchronization
```apex
// Sync Project details to Task records
trigger ProjectTaskSyncTrigger on Project_Task__c (before insert) {
    if (Trigger.isBefore && Trigger.isInsert) {
        RecordSyncUtil.syncFromRelatedRecords(
            Trigger.new,
            'ProjectTask_Project_Sync_Fields',
            'Project__c',
            Project__c.SObjectType
        );
    }
}
```

## Troubleshooting

### Common Issues

#### 1. Fields Not Syncing
- **Check Field Set**: Ensure field is included in the field set
- **Verify Relationship**: Confirm the lookup field contains valid IDs
- **Review Metadata**: Check custom metadata for non-twin field mappings

#### 2. Deployment Failures
- **API Version**: Ensure Salesforce API version is 60.0 or higher
- **Permissions**: Verify user has necessary object and field permissions
- **Dependencies**: Ensure all required components are included

#### 3. Test Failures
- **Test Data**: Verify test creates required relationships
- **Field Accessibility**: Ensure test user has access to all fields
- **Trigger Context**: Confirm trigger runs in appropriate context

### Debug Mode

Enable debug logging to troubleshoot synchronization issues:

```apex
// Add to your trigger for debugging
if (System.isDebugMode()) {
    System.debug('Host Records: ' + hostRecords.size());
    System.debug('Field Set: ' + sourceFieldSetName);
    System.debug('Relation Field: ' + relationFieldName);
}
```

## Contributing

We welcome contributions to improve RecordSyncUtil! Here's how you can help:

### Development Setup
1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Make your changes
4. Write/update tests
5. Commit your changes (`git commit -m 'Add amazing feature'`)
6. Push to the branch (`git push origin feature/amazing-feature`)
7. Open a Pull Request

### Contribution Guidelines
- Follow Salesforce best practices and naming conventions
- Include comprehensive test coverage for new features
- Update documentation for any API changes
- Use meaningful commit messages
- Ensure all tests pass before submitting PR

### Code Standards
- Use meaningful variable and method names
- Include proper error handling
- Add XML documentation comments
- Follow the existing code formatting
- Implement defensive programming practices

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

### MIT License Summary
- ✅ **Commercial use**: You can use this in commercial projects
- ✅ **Modification**: You can modify the code
- ✅ **Distribution**: You can distribute the modified code
- ✅ **Private use**: You can use it for private projects
- ❌ **Liability**: The authors are not liable for any damages
- ❌ **Warranty**: No warranty provided

## Support

### Documentation
- [Salesforce Field Sets Guide](https://help.salesforce.com/articleView?id=sf.fields_sets.htm)
- [Custom Metadata Types](https://help.salesforce.com/articleView?id=sf.custommetadatatypes.htm)
- [Apex Trigger Best Practices](https://developer.salesforce.com/docs/atlas.en-us.apexcode.meta/apexcode/apex_triggers_best_pract.htm)

### Community
- Create issues for bugs or feature requests
- Join discussions for general questions
- Contribute documentation improvements

### Professional Support
For enterprise support and custom development, please contact the maintainers.

## Changelog

### Version 1.0.0 (Current)
- Initial release
- Core synchronization functionality
- Custom metadata support
- Comprehensive test coverage
- Sample implementations

### Roadmap
- [ ] Batch processing improvements
- [ ] Advanced field transformation support
- [ ] Real-time synchronization options
- [ ] Admin configuration interface
- [ ] Performance monitoring dashboard

---

**Author**: Ferry Cendra  
**Last Updated**: November 2025  
**Version**: 1.0.0

For more information and updates, visit the [GitHub repository](https://github.com/your-org/RecordSyncUtil).
