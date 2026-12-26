/**
 * @description Test-only utility providing isolated User provisioning with the
 *              InfluenceIQ_Admin Permission Set assigned, so tests compiled on
 *              API v68.0 (user mode by default) can exercise production code's
 *              with sharing / WITH USER_MODE / AccessLevel.USER_MODE checks
 *              realistically without depending on deploying-user permissions.
 */
@isTest(SeeAllData=false)
public class InfluenceIQTestDataFactory {
    public static final String ADMIN_ALIAS = 'iiqadm';
    public static final String ADMIN_LAST_NAME = 'InfluenceIQTestAdmin';
    private static final String PERM_SET_NAME = 'InfluenceIQ_Admin';

    /**
     * @description Creates a unique test User with the running admin's profile and
     *              assigns the InfluenceIQ_Admin Permission Set inside an isolated
     *              System.runAs block to prevent MIXED_DML_OPERATION errors when
     *              callers subsequently insert custom sObjects.
     */
    public static User createAdminUser() {
        User testAdmin;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            String uniqueToken =
                String.valueOf(DateTime.now().getTime()) +
                String.valueOf(Math.abs(Crypto.getRandomInteger()));

            testAdmin = new User(
                FirstName = 'InfluenceIQ',
                LastName = ADMIN_LAST_NAME,
                Alias = ADMIN_ALIAS,
                Email = 'influenceiq.testadmin@example.com',
                Username = 'iiq.testadmin.' + uniqueToken + '@example.com.test',
                CommunityNickname = 'iiqadm' + uniqueToken.right(12),
                TimeZoneSidKey = 'America/Los_Angeles',
                LocaleSidKey = 'en_US',
                EmailEncodingKey = 'UTF-8',
                LanguageLocaleKey = 'en_US',
                ProfileId = UserInfo.getProfileId()
            );
            insert as system testAdmin;

            List<PermissionSet> psList = [
                SELECT Id
                FROM PermissionSet
                WHERE Name = :PERM_SET_NAME
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            System.assertEquals(
                false,
                psList.isEmpty(),
                'Permission Set "' + PERM_SET_NAME + '" must be deployed for tests to run in User Mode.'
            );

            PermissionSetAssignment psa = new PermissionSetAssignment(
                AssigneeId = testAdmin.Id,
                PermissionSetId = psList[0].Id
            );
            insert as system psa;
        }
        return testAdmin;
    }

    /**
     * @description Retrieves the test admin User created in @TestSetup, creating one
     *              if none exists in the current test context.
     */
    public static User getAdminUser() {
        List<User> existing = [
            SELECT Id, Username
            FROM User
            WHERE Alias = :ADMIN_ALIAS AND LastName = :ADMIN_LAST_NAME
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return existing.isEmpty() ? createAdminUser() : existing[0];
    }
}
