@isTest(SeeAllData=false)
private class InfluencerScoringServiceTest {
    private static List<ScoringWeightService.WeightConfig> defaultTestWeights() {
        return new List<ScoringWeightService.WeightConfig>{
            new ScoringWeightService.WeightConfig('ENGAGEMENT_RATE', 'Engagement Rate', 0.30, 10.00, true, ''),
            new ScoringWeightService.WeightConfig('FOLLOWER_GROWTH', 'Follower Growth', 0.20, 25.00, true, ''),
            new ScoringWeightService.WeightConfig('AUDIENCE_FIT', 'Audience Fit', 0.25, 100.00, true, ''),
            new ScoringWeightService.WeightConfig('CAMPAIGN_ROI', 'Campaign ROI', 0.25, 300.00, true, '')
        };
    }

    @TestSetup
    static void setupUser() {
        InfluenceIQTestDataFactory.createAdminUser();
    }

    @isTest
    static void testScoreCalculationAllFourMetrics() {
        User adminUser = InfluenceIQTestDataFactory.getAdminUser();
        ScoringWeightService.clearCache();
        ScoringWeightService.testWeightOverrides = defaultTestWeights();

        Influencer__c inf = new Influencer__c(
            Name = 'Alex Rivera',
            Primary_Handle__c = '@alexfitness',
            Niche__c = 'Fitness',
            Active__c = true,
            Rate_Per_Post__c = 1500
        );
        insert as system inf;

        // 2 active profiles: Avg ER = (6 + 10) / 2 = 8% -> norm = 80; Avg Fit = (80 + 100) / 2 = 90 -> norm = 90
        // 1 inactive profile should be ignored
        insert as system new List<Social_Profile__c>{
            new Social_Profile__c(
                Influencer__c = inf.Id,
                Platform__c = 'Instagram',
                Handle__c = '@alexfitness',
                Followers__c = 50000,
                Engagement_Rate__c = 6.00,
                Audience_Fit_Score__c = 80.00,
                Active__c = true
            ),
            new Social_Profile__c(
                Influencer__c = inf.Id,
                Platform__c = 'YouTube',
                Handle__c = 'AlexFitnessYT',
                Followers__c = 70000,
                Engagement_Rate__c = 10.00,
                Audience_Fit_Score__c = 100.00,
                Active__c = true
            ),
            new Social_Profile__c(
                Influencer__c = inf.Id,
                Platform__c = 'X',
                Handle__c = '@alexold',
                Followers__c = 5000,
                Engagement_Rate__c = 0.50,
                Audience_Fit_Score__c = 10.00,
                Active__c = false
            )
        };

        // Growth: 100,000 -> 120,000 = 20% -> norm against 25% = 80.00
        insert as system new List<Metric_Snapshot__c>{
            new Metric_Snapshot__c(
                Influencer__c = inf.Id,
                Snapshot_Date__c = Date.today().addDays(-30),
                Follower_Count__c = 100000
            ),
            new Metric_Snapshot__c(
                Influencer__c = inf.Id,
                Snapshot_Date__c = Date.today(),
                Follower_Count__c = 120000
            )
        };

        Brand_Campaign__c camp = new Brand_Campaign__c(
            Name = 'Spring Fitness Launch',
            Brand_Name__c = 'PulseWear',
            Target_Niche__c = 'Fitness',
            Budget__c = 10000,
            Status__c = 'Completed'
        );
        insert as system camp;

        // Completed collab: Spend = 1000, Revenue = 3400 -> ROI = 240% -> norm against 300% = 80.00
        // Non-completed and zero-fee / blank-revenue collabs should be safely ignored
        insert as system new List<Collaboration__c>{
            new Collaboration__c(
                Brand_Campaign__c = camp.Id,
                Influencer__c = inf.Id,
                Status__c = 'Completed',
                Agreed_Fee__c = 1000,
                Revenue_Generated__c = 3400
            ),
            new Collaboration__c(
                Brand_Campaign__c = camp.Id,
                Influencer__c = inf.Id,
                Status__c = 'Invited',
                Agreed_Fee__c = 500,
                Revenue_Generated__c = 5000
            ),
            new Collaboration__c(
                Brand_Campaign__c = camp.Id,
                Influencer__c = inf.Id,
                Status__c = 'Completed',
                Agreed_Fee__c = 0,
                Revenue_Generated__c = 2000
            ),
            new Collaboration__c(
                Brand_Campaign__c = camp.Id,
                Influencer__c = inf.Id,
                Status__c = 'Completed',
                Agreed_Fee__c = 500,
                Revenue_Generated__c = null
            )
        };

        System.runAs(adminUser) {
            Test.startTest();
            InfluencerScoringService.ScoringResult res = InfluencerScoringService.scoreInfluencers(
                new Set<Id>{ inf.Id },
                true
            );
            Test.stopTest();

            // Expected composite: (80 * 0.30) + (80 * 0.20) + (90 * 0.25) + (80 * 0.25)
            // = 24 + 16 + 22.5 + 20 = 82.50 (Gold)
            Influencer__c updated = [
                SELECT
                    Avg_Engagement_Rate__c,
                    Follower_Growth_Rate__c,
                    Avg_Campaign_ROI__c,
                    Engagement_Score__c,
                    Growth_Score__c,
                    Audience_Fit_Score__c,
                    ROI_Score__c,
                    InfluenceIQ_Score__c,
                    Tier__c,
                    Last_Scored_Date__c
                FROM Influencer__c
                WHERE Id = :inf.Id
            ];

            System.assertEquals(1, res.processedCount);
            System.assertEquals(1, res.updatedCount);
            System.assertEquals(1, res.snapshotCount);
            System.assertEquals(0, res.errors.size(), 'Unexpected errors: ' + res.errors);

            System.assertEquals(8.00, updated.Avg_Engagement_Rate__c);
            System.assertEquals(20.00, updated.Follower_Growth_Rate__c);
            System.assertEquals(240.00, updated.Avg_Campaign_ROI__c);

            System.assertEquals(80.00, updated.Engagement_Score__c);
            System.assertEquals(80.00, updated.Growth_Score__c);
            System.assertEquals(90.00, updated.Audience_Fit_Score__c);
            System.assertEquals(80.00, updated.ROI_Score__c);
            System.assertEquals(82.50, updated.InfluenceIQ_Score__c);
            System.assertEquals(InfluencerScoringService.TIER_GOLD, updated.Tier__c);
            System.assertNotEquals(null, updated.Last_Scored_Date__c);

            List<Metric_Snapshot__c> snaps = [
                SELECT Id, Snapshot_Date__c, InfluenceIQ_Score__c
                FROM Metric_Snapshot__c
                WHERE Influencer__c = :inf.Id AND Snapshot_Date__c = :Date.today() AND InfluenceIQ_Score__c != null
            ];
            System.assertEquals(1, snaps.size(), 'Expected 1 new snapshot created with InfluenceIQ score.');
            System.assertEquals(82.50, snaps[0].InfluenceIQ_Score__c);
        }
    }

    @isTest
    static void testNormalizationCapAndZeroBenchmark() {
        Test.startTest();
        Decimal capped = InfluencerScoringService.normalizeScore(500, 300);
        Decimal exact = InfluencerScoringService.normalizeScore(5, 10);
        Decimal zeroBench = InfluencerScoringService.normalizeScore(8, 0);
        Decimal negBench = InfluencerScoringService.normalizeScore(8, -10);
        Decimal nullBench = InfluencerScoringService.normalizeScore(8, null);
        Decimal nullActual = InfluencerScoringService.normalizeScore(null, 10);
        Decimal negActual = InfluencerScoringService.normalizeScore(-5, 10);
        Test.stopTest();

        System.assertEquals(100.00, capped, 'Scores above benchmark should cap at 100.');
        System.assertEquals(50.00, exact, 'Half benchmark should normalize to 50.');
        System.assertEquals(0.00, zeroBench, 'Zero benchmark must safely return 0.');
        System.assertEquals(0.00, negBench, 'Negative benchmark must safely return 0.');
        System.assertEquals(0.00, nullBench, 'Null benchmark must safely return 0.');
        System.assertEquals(0.00, nullActual, 'Null actual value must safely return 0.');
        System.assertEquals(0.00, negActual, 'Negative actual value must clamp to 0.');
    }

    @isTest
    static void testTierBoundaries() {
        System.assertEquals('Platinum', InfluencerScoringService.assignTier(100.00));
        System.assertEquals('Platinum', InfluencerScoringService.assignTier(85.00));
        System.assertEquals('Gold', InfluencerScoringService.assignTier(84.99));
        System.assertEquals('Gold', InfluencerScoringService.assignTier(70.00));
        System.assertEquals('Silver', InfluencerScoringService.assignTier(69.99));
        System.assertEquals('Silver', InfluencerScoringService.assignTier(50.00));
        System.assertEquals('Bronze', InfluencerScoringService.assignTier(49.99));
        System.assertEquals('Bronze', InfluencerScoringService.assignTier(0.00));
        System.assertEquals('Bronze', InfluencerScoringService.assignTier(null));
    }

    @isTest
    static void testMissingRelatedRecordsAndZeroBenchmarkInService() {
        User adminUser = InfluenceIQTestDataFactory.getAdminUser();
        ScoringWeightService.clearCache();
        ScoringWeightService.testWeightOverrides = new List<ScoringWeightService.WeightConfig>{
            new ScoringWeightService.WeightConfig('ENGAGEMENT_RATE', 'Engagement Rate', 0.30, 0.00, true, ''),
            new ScoringWeightService.WeightConfig('FOLLOWER_GROWTH', 'Follower Growth', 0.20, 0.00, true, ''),
            new ScoringWeightService.WeightConfig('AUDIENCE_FIT', 'Audience Fit', 0.25, 100.00, true, ''),
            new ScoringWeightService.WeightConfig('CAMPAIGN_ROI', 'Campaign ROI', 0.25, 0.00, true, '')
        };

        Influencer__c inf = new Influencer__c(
            Name = 'New Creator',
            Primary_Handle__c = '@newcreator',
            Niche__c = 'Tech',
            Active__c = true,
            Audience_Fit_Score__c = 60.00
        );
        insert as system inf;

        System.runAs(adminUser) {
            Test.startTest();
            InfluencerScoringService.ScoringResult res = InfluencerScoringService.scoreInfluencers(
                new Set<Id>{ inf.Id }
            );
            Test.stopTest();

            Influencer__c updated = [
                SELECT
                    Engagement_Score__c,
                    Growth_Score__c,
                    Audience_Fit_Score__c,
                    ROI_Score__c,
                    InfluenceIQ_Score__c,
                    Tier__c,
                    Last_Scored_Date__c
                FROM Influencer__c
                WHERE Id = :inf.Id
            ];

            System.assertEquals(1, res.updatedCount);
            System.assertEquals(0.00, updated.Engagement_Score__c);
            System.assertEquals(0.00, updated.Growth_Score__c);
            System.assertEquals(60.00, updated.Audience_Fit_Score__c, 'Should fall back to influencer fit score.');
            System.assertEquals(0.00, updated.ROI_Score__c);
            System.assertEquals(15.00, updated.InfluenceIQ_Score__c, '60 * 0.25 = 15.00.');
            System.assertEquals('Bronze', updated.Tier__c);
            System.assertNotEquals(null, updated.Last_Scored_Date__c);
        }
    }

    @isTest
    static void testEmptyInputReturnsCleanly() {
        Test.startTest();
        InfluencerScoringService.ScoringResult nullRes = InfluencerScoringService.scoreInfluencers(null);
        InfluencerScoringService.ScoringResult emptyRes = InfluencerScoringService.scoreInfluencers(new Set<Id>());
        Test.stopTest();

        System.assertEquals(0, nullRes.processedCount);
        System.assertEquals(0, emptyRes.processedCount);
    }

    @isTest
    static void testBulkScoring200Influencers() {
        User adminUser = InfluenceIQTestDataFactory.getAdminUser();
        ScoringWeightService.clearCache();
        ScoringWeightService.testWeightOverrides = defaultTestWeights();

        List<Influencer__c> influencers = new List<Influencer__c>();
        for (Integer i = 0; i < 200; i++) {
            influencers.add(
                new Influencer__c(
                    Name = 'Bulk Creator ' + i,
                    Primary_Handle__c = '@bulkcreator' + i,
                    Niche__c = 'Lifestyle',
                    Active__c = true,
                    Rate_Per_Post__c = 500
                )
            );
        }
        insert as system influencers;

        Brand_Campaign__c camp = new Brand_Campaign__c(
            Name = 'Bulk Campaign',
            Brand_Name__c = 'AcmeBrand',
            Target_Niche__c = 'Lifestyle',
            Budget__c = 500000,
            Status__c = 'Completed'
        );
        insert as system camp;

        List<Social_Profile__c> profiles = new List<Social_Profile__c>();
        List<Metric_Snapshot__c> snapshots = new List<Metric_Snapshot__c>();
        List<Collaboration__c> collabs = new List<Collaboration__c>();
        Set<Id> infIds = new Set<Id>();

        for (Influencer__c inf : influencers) {
            infIds.add(inf.Id);
            profiles.add(
                new Social_Profile__c(
                    Influencer__c = inf.Id,
                    Platform__c = 'Instagram',
                    Handle__c = inf.Primary_Handle__c,
                    Followers__c = 10000,
                    Engagement_Rate__c = 10.00,
                    Audience_Fit_Score__c = 100.00,
                    Active__c = true
                )
            );
            snapshots.add(
                new Metric_Snapshot__c(
                    Influencer__c = inf.Id,
                    Snapshot_Date__c = Date.today().addDays(-30),
                    Follower_Count__c = 10000
                )
            );
            snapshots.add(
                new Metric_Snapshot__c(
                    Influencer__c = inf.Id,
                    Snapshot_Date__c = Date.today(),
                    Follower_Count__c = 12500
                )
            );
            collabs.add(
                new Collaboration__c(
                    Brand_Campaign__c = camp.Id,
                    Influencer__c = inf.Id,
                    Status__c = 'Completed',
                    Agreed_Fee__c = 1000,
                    Revenue_Generated__c = 4000
                )
            );
        }
        insert as system profiles;
        insert as system snapshots;
        insert as system collabs;

        System.runAs(adminUser) {
            Test.startTest();
            InfluencerScoringService.ScoringResult res = InfluencerScoringService.scoreInfluencers(infIds, false);
            Test.stopTest();

            System.assertEquals(200, res.processedCount);
            System.assertEquals(200, res.updatedCount);
            System.assertEquals(0, res.errors.size(), 'Bulk scoring should complete with zero errors.');

            List<Influencer__c> scored = [
                SELECT InfluenceIQ_Score__c, Tier__c
                FROM Influencer__c
                WHERE Id IN :infIds
            ];
            for (Influencer__c inf : scored) {
                System.assertEquals(100.00, inf.InfluenceIQ_Score__c, 'Every bulk record should score 100.00.');
                System.assertEquals('Platinum', inf.Tier__c, 'Every bulk record should be Platinum tier.');
            }
        }
    }
}
