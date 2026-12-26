@isTest(SeeAllData=false)
private class InfluencerScoringAsyncTest {
    private static List<ScoringWeightService.WeightConfig> defaultTestWeights() {
        return new List<ScoringWeightService.WeightConfig>{
            new ScoringWeightService.WeightConfig('ENGAGEMENT_RATE', 'Engagement Rate', 0.30, 10.00, true, ''),
            new ScoringWeightService.WeightConfig('FOLLOWER_GROWTH', 'Follower Growth', 0.20, 25.00, true, ''),
            new ScoringWeightService.WeightConfig('AUDIENCE_FIT', 'Audience Fit', 0.25, 100.00, true, ''),
            new ScoringWeightService.WeightConfig('CAMPAIGN_ROI', 'Campaign ROI', 0.25, 300.00, true, '')
        };
    }

    @TestSetup
    static void setupTestData() {
        InfluenceIQTestDataFactory.createAdminUser();

        List<Influencer__c> influencers = new List<Influencer__c>{
            new Influencer__c(
                Name = 'Maya Patel',
                Primary_Handle__c = '@mayatech',
                Niche__c = 'Tech',
                Active__c = true,
                Rate_Per_Post__c = 1200
            ),
            new Influencer__c(
                Name = 'Jordan Lee',
                Primary_Handle__c = '@jordanfitness',
                Niche__c = 'Fitness',
                Active__c = true,
                Rate_Per_Post__c = 900
            ),
            new Influencer__c(
                Name = 'Inactive Creator',
                Primary_Handle__c = '@inactivecreator',
                Niche__c = 'Travel',
                Active__c = false,
                Rate_Per_Post__c = 600
            )
        };
        insert as system influencers;

        insert as system new List<Social_Profile__c>{
            new Social_Profile__c(
                Influencer__c = influencers[0].Id,
                Platform__c = 'YouTube',
                Handle__c = 'MayaTech',
                Followers__c = 100000,
                Engagement_Rate__c = 8.00,
                Audience_Fit_Score__c = 90.00,
                Active__c = true
            ),
            new Social_Profile__c(
                Influencer__c = influencers[1].Id,
                Platform__c = 'Instagram',
                Handle__c = '@jordanfitness',
                Followers__c = 50000,
                Engagement_Rate__c = 6.00,
                Audience_Fit_Score__c = 80.00,
                Active__c = true
            )
        };

        insert as system new List<Metric_Snapshot__c>{
            new Metric_Snapshot__c(
                Influencer__c = influencers[0].Id,
                Snapshot_Date__c = Date.today().addDays(-30),
                Follower_Count__c = 80000
            ),
            new Metric_Snapshot__c(
                Influencer__c = influencers[0].Id,
                Snapshot_Date__c = Date.today(),
                Follower_Count__c = 100000
            )
        };

        Brand_Campaign__c camp = new Brand_Campaign__c(
            Name = 'Async Test Campaign',
            Brand_Name__c = 'NovaTech',
            Target_Niche__c = 'Tech',
            Budget__c = 20000,
            Status__c = 'Completed'
        );
        insert as system camp;

        insert as system new Collaboration__c(
            Brand_Campaign__c = camp.Id,
            Influencer__c = influencers[0].Id,
            Status__c = 'Completed',
            Agreed_Fee__c = 1000,
            Revenue_Generated__c = 4000
        );
    }

    @isTest
    static void testQueueableRecalculatesSelectedInfluencers() {
        User adminUser = InfluenceIQTestDataFactory.getAdminUser();
        ScoringWeightService.clearCache();
        ScoringWeightService.testWeightOverrides = defaultTestWeights();

        System.runAs(adminUser) {
            Influencer__c maya = [SELECT Id FROM Influencer__c WHERE Primary_Handle__c = '@mayatech' LIMIT 1];
            Influencer__c jordan = [SELECT Id FROM Influencer__c WHERE Primary_Handle__c = '@jordanfitness' LIMIT 1];

            Test.startTest();
            Id jobId = InfluencerScoringQueueable.enqueue(new Set<Id>{ maya.Id }, true);
            Test.stopTest();

            System.assertNotEquals(null, jobId, 'Queueable job ID should be returned.');
            System.assertEquals(null, InfluencerScoringQueueable.lastExceptionMessage);
            System.assertEquals(1, InfluencerScoringQueueable.lastResult.updatedCount);
            System.assertEquals(1, InfluencerScoringQueueable.lastResult.snapshotCount);

            // Maya: ER=80 (0.30=24), Growth=25%->100 (0.20=20), Fit=90 (0.25=22.5), ROI=300%->100 (0.25=25) => 91.50 (Platinum)
            Influencer__c updatedMaya = [
                SELECT InfluenceIQ_Score__c, Tier__c, Last_Scored_Date__c
                FROM Influencer__c
                WHERE Id = :maya.Id
            ];
            System.assertEquals(91.50, updatedMaya.InfluenceIQ_Score__c);
            System.assertEquals('Platinum', updatedMaya.Tier__c);
            System.assertNotEquals(null, updatedMaya.Last_Scored_Date__c);

            // Unselected influencer should remain untouched
            Influencer__c untouchedJordan = [
                SELECT InfluenceIQ_Score__c
                FROM Influencer__c
                WHERE Id = :jordan.Id
            ];
            System.assertEquals(null, untouchedJordan.InfluenceIQ_Score__c);
        }
    }

    @isTest
    static void testQueueableEmptyInputAndErrorHandling() {
        User adminUser = InfluenceIQTestDataFactory.getAdminUser();
        System.assertEquals(null, InfluencerScoringQueueable.enqueue(null));
        System.assertEquals(null, InfluencerScoringQueueable.enqueue(new Set<Id>()));

        // Force invalid scoring weights to verify safe exception handling inside Queueable
        ScoringWeightService.clearCache();
        ScoringWeightService.testWeightOverrides = new List<ScoringWeightService.WeightConfig>{
            new ScoringWeightService.WeightConfig('ENGAGEMENT_RATE', 'Engagement Rate', 0.40, 10, true, '')
        };

        System.runAs(adminUser) {
            Influencer__c maya = [SELECT Id FROM Influencer__c WHERE Primary_Handle__c = '@mayatech' LIMIT 1];

            Test.startTest();
            Id jobId = InfluencerScoringQueueable.enqueueFromDashboard(new Set<Id>{ maya.Id }, false);
            Test.stopTest();

            System.assertNotEquals(null, jobId, 'Job should enqueue cleanly.');
            System.assertNotEquals(
                null,
                InfluencerScoringQueueable.lastExceptionMessage,
                'Expected Queueable to capture config exception safely without crashing.'
            );
            System.assert(
                InfluencerScoringQueueable.lastExceptionMessage.contains('1.00'),
                'Captured error should describe the invalid weight total.'
            );
        }
    }

    @isTest
    static void testBatchBulkRecalculatesActiveOnly() {
        User adminUser = InfluenceIQTestDataFactory.getAdminUser();
        ScoringWeightService.clearCache();
        ScoringWeightService.testWeightOverrides = defaultTestWeights();

        // Setup already has 2 active influencers + 1 inactive; add 198 active to reach 200 total active (1 chunk)
        List<Influencer__c> extraInfluencers = new List<Influencer__c>();
        for (Integer i = 0; i < 198; i++) {
            extraInfluencers.add(
                new Influencer__c(
                    Name = 'Batch Creator ' + i,
                    Primary_Handle__c = '@batch' + i,
                    Niche__c = 'Lifestyle',
                    Active__c = true,
                    Audience_Fit_Score__c = 80.00
                )
            );
        }
        insert as system extraInfluencers;

        System.runAs(adminUser) {
            Test.startTest();
            Id batchId = InfluencerScoringBatch.runBatch(true, InfluencerScoringBatch.DEFAULT_BATCH_SIZE);
            Test.stopTest();

            System.assertNotEquals(null, batchId, 'Batch job ID should be returned.');
            System.assertEquals(0, InfluencerScoringBatch.lastFailedChunks, 'No batch chunks should fail.');
            System.assertEquals(200, InfluencerScoringBatch.lastTotalUpdated, 'All 200 active influencers should be updated.');
            System.assertNotEquals(null, InfluencerScoringBatch.lastFinishSummary);

            Integer scoredActiveCount = [
                SELECT COUNT()
                FROM Influencer__c
                WHERE Active__c = true AND Last_Scored_Date__c != null
            ];
            System.assertEquals(200, scoredActiveCount, 'Every active influencer should have Last_Scored_Date__c set.');

            Influencer__c inactive = [
                SELECT InfluenceIQ_Score__c, Last_Scored_Date__c
                FROM Influencer__c
                WHERE Active__c = false
                LIMIT 1
            ];
            System.assertEquals(null, inactive.InfluenceIQ_Score__c, 'Inactive influencer must be excluded from batch.');
            System.assertEquals(null, inactive.Last_Scored_Date__c);
        }
    }

    @isTest
    static void testBatchHandlesInvalidWeightsGracefully() {
        User adminUser = InfluenceIQTestDataFactory.getAdminUser();
        ScoringWeightService.clearCache();
        ScoringWeightService.testWeightOverrides = new List<ScoringWeightService.WeightConfig>{
            new ScoringWeightService.WeightConfig('ENGAGEMENT_RATE', 'Engagement Rate', 0.50, 10, true, '')
        };

        System.runAs(adminUser) {
            Test.startTest();
            Id batchId = InfluencerScoringQueueable.enqueueFromDashboard(null, false);
            Test.stopTest();

            System.assertNotEquals(null, batchId, 'Dashboard entry point should launch batch when IDs are null.');
            System.assertEquals(1, InfluencerScoringBatch.lastFailedChunks, 'Invalid metadata should record failed chunk.');
            System.assertEquals(false, InfluencerScoringBatch.lastErrors.isEmpty(), 'Error message should be captured.');
        }
    }

    @isTest
    static void testSchedulerPreventsDuplicatesAndAborts() {
        String testJobName = 'InfluenceIQ Test Nightly Schedule';

        Test.startTest();
        Id firstJobId = InfluencerScoringScheduler.scheduleJob(
            testJobName,
            InfluencerScoringScheduler.NIGHTLY_2AM_CRON,
            true
        );
        Id duplicateJobId = InfluencerScoringScheduler.scheduleJob(
            testJobName,
            InfluencerScoringScheduler.NIGHTLY_2AM_CRON,
            true
        );
        Boolean scheduled = InfluencerScoringScheduler.isAlreadyScheduled(testJobName);

        CronTrigger ct = [
            SELECT Id, CronExpression, State
            FROM CronTrigger
            WHERE Id = :firstJobId
            WITH SYSTEM_MODE
        ];
        Integer abortedCount = InfluencerScoringScheduler.abortExistingJobs(testJobName);
        Boolean afterAbort = InfluencerScoringScheduler.isAlreadyScheduled(testJobName);
        Test.stopTest();

        System.assertEquals(firstJobId, duplicateJobId, 'Duplicate schedule call must return existing job ID.');
        System.assertEquals(true, scheduled, 'isAlreadyScheduled should return true before abort.');
        System.assertEquals('0 0 2 * * ?', ct.CronExpression, 'Cron expression should target 2:00 AM nightly.');
        System.assertEquals(1, abortedCount, 'Expected 1 scheduled job to be aborted.');
        System.assertEquals(false, afterAbort, 'isAlreadyScheduled should return false after abort.');
    }

    @isTest
    static void testSchedulerExecuteStartsBatchAndScores() {
        User adminUser = InfluenceIQTestDataFactory.getAdminUser();
        ScoringWeightService.clearCache();
        ScoringWeightService.testWeightOverrides = defaultTestWeights();

        System.runAs(adminUser) {
            Test.startTest();
            new InfluencerScoringScheduler(false).execute(null);
            Test.stopTest();

            Influencer__c maya = [
                SELECT InfluenceIQ_Score__c, Tier__c
                FROM Influencer__c
                WHERE Primary_Handle__c = '@mayatech'
                LIMIT 1
            ];
            System.assertEquals(91.50, maya.InfluenceIQ_Score__c, 'Scheduler should trigger batch that scores active influencers.');
            System.assertEquals('Platinum', maya.Tier__c);
        }
    }

    @isTest
    static void testScheduleNightlyDefaultHelper() {
        Test.startTest();
        Id jobId = InfluencerScoringScheduler.scheduleNightly();
        CronTrigger ct = [SELECT Id, CronExpression FROM CronTrigger WHERE Id = :jobId WITH SYSTEM_MODE];
        InfluencerScoringScheduler.abortExistingJobs(InfluencerScoringScheduler.DEFAULT_JOB_NAME);
        Test.stopTest();

        System.assertEquals(InfluencerScoringScheduler.NIGHTLY_2AM_CRON, ct.CronExpression);
    }
}
