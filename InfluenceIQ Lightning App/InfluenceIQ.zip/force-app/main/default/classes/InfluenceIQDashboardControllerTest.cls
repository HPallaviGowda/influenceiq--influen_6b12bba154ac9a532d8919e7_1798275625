@isTest(SeeAllData=false)
private class InfluenceIQDashboardControllerTest {
    private static List<ScoringWeightService.WeightConfig> defaultTestWeights() {
        return new List<ScoringWeightService.WeightConfig>{
            new ScoringWeightService.WeightConfig('ENGAGEMENT_RATE', 'Engagement Rate', 0.30, 10.00, true, ''),
            new ScoringWeightService.WeightConfig('FOLLOWER_GROWTH', 'Follower Growth', 0.20, 25.00, true, ''),
            new ScoringWeightService.WeightConfig('AUDIENCE_FIT', 'Audience Fit', 0.25, 100.00, true, ''),
            new ScoringWeightService.WeightConfig('CAMPAIGN_ROI', 'Campaign ROI', 0.25, 300.00, true, '')
        };
    }

    @TestSetup
    static void setupData() {
        InfluenceIQTestDataFactory.createAdminUser();

        List<Influencer__c> influencers = new List<Influencer__c>{
            new Influencer__c(
                Name = 'Alpha Fit',
                Primary_Handle__c = '@alphafit',
                Niche__c = 'Fitness',
                Tier__c = 'Platinum',
                Active__c = true,
                InfluenceIQ_Score__c = 92.00,
                Avg_Engagement_Rate__c = 8.50,
                Rate_Per_Post__c = 1500
            ),
            new Influencer__c(
                Name = 'Beta Tech',
                Primary_Handle__c = '@betatech',
                Niche__c = 'Tech',
                Tier__c = 'Gold',
                Active__c = true,
                InfluenceIQ_Score__c = 76.00,
                Avg_Engagement_Rate__c = 6.00,
                Rate_Per_Post__c = 1000
            ),
            new Influencer__c(
                Name = 'Gamma Fit',
                Primary_Handle__c = '@gammafit',
                Niche__c = 'Fitness',
                Tier__c = 'Silver',
                Active__c = true,
                InfluenceIQ_Score__c = 58.00,
                Avg_Engagement_Rate__c = 4.20,
                Rate_Per_Post__c = 500
            ),
            new Influencer__c(
                Name = 'Inactive Star',
                Primary_Handle__c = '@inactivestar',
                Niche__c = 'Tech',
                Tier__c = 'Platinum',
                Active__c = false,
                InfluenceIQ_Score__c = 95.00,
                Rate_Per_Post__c = 2000
            )
        };
        insert as system influencers;

        insert as system new List<Social_Profile__c>{
            new Social_Profile__c(
                Influencer__c = influencers[0].Id,
                Platform__c = 'Instagram',
                Handle__c = '@alphafit',
                Followers__c = 100000,
                Engagement_Rate__c = 8.50,
                Audience_Fit_Score__c = 92.00,
                Active__c = true
            ),
            new Social_Profile__c(
                Influencer__c = influencers[1].Id,
                Platform__c = 'YouTube',
                Handle__c = 'BetaTechYT',
                Followers__c = 60000,
                Engagement_Rate__c = 6.00,
                Audience_Fit_Score__c = 80.00,
                Active__c = true
            ),
            new Social_Profile__c(
                Influencer__c = influencers[2].Id,
                Platform__c = 'Instagram',
                Handle__c = '@gammafit',
                Followers__c = 40000,
                Engagement_Rate__c = 4.20,
                Audience_Fit_Score__c = 65.00,
                Active__c = true
            )
        };

        insert as system new List<Metric_Snapshot__c>{
            new Metric_Snapshot__c(
                Influencer__c = influencers[0].Id,
                Snapshot_Date__c = Date.today().addDays(-10),
                Follower_Count__c = 95000,
                Engagement_Rate__c = 8.00,
                InfluenceIQ_Score__c = 88.00
            ),
            new Metric_Snapshot__c(
                Influencer__c = influencers[0].Id,
                Snapshot_Date__c = Date.today().addDays(-2),
                Follower_Count__c = 100000,
                Engagement_Rate__c = 8.50,
                InfluenceIQ_Score__c = 92.00
            ),
            new Metric_Snapshot__c(
                Influencer__c = influencers[1].Id,
                Snapshot_Date__c = Date.today().addDays(-2),
                Follower_Count__c = 60000,
                Engagement_Rate__c = 6.00,
                InfluenceIQ_Score__c = 76.00
            )
        };

        List<Brand_Campaign__c> campaigns = new List<Brand_Campaign__c>{
            new Brand_Campaign__c(
                Name = 'Active Fitness Push',
                Brand_Name__c = 'FitCore',
                Target_Niche__c = 'Fitness',
                Budget__c = 15000,
                Status__c = 'Active'
            ),
            new Brand_Campaign__c(
                Name = 'Planned Tech Drop',
                Brand_Name__c = 'ByteGear',
                Target_Niche__c = 'Tech',
                Budget__c = 10000,
                Status__c = 'Planned'
            )
        };
        insert as system campaigns;

        insert as system new Collaboration__c(
            Brand_Campaign__c = campaigns[0].Id,
            Influencer__c = influencers[0].Id,
            Status__c = 'Completed',
            Agreed_Fee__c = 1500,
            Actual_Reach__c = 85000,
            Revenue_Generated__c = 4500
        );
    }

    @isTest
    static void testGetDashboardSummaryKPIsAndBreakdowns() {
        User adminUser = InfluenceIQTestDataFactory.getAdminUser();

        System.runAs(adminUser) {
            Test.startTest();
            InfluenceIQDashboardController.DashboardSummary summary =
                InfluenceIQDashboardController.getDashboardSummary();
            Test.stopTest();

            System.assertEquals(3, summary.totalInfluencers, 'Should count only active influencers.');
            // Avg of 92, 76, 58 = 226 / 3 = 75.33
            System.assertEquals(75.33, summary.avgScore);
            System.assertEquals(1, summary.activeCampaigns, 'Should count only Active campaigns.');
            System.assertEquals(200000, summary.totalFollowers);
            System.assertEquals(85000, summary.totalReach);
            System.assertEquals(4, summary.tierCounts.size(), 'All 4 tiers should be returned.');
            System.assertEquals(1, summary.tierCounts[0].count, 'Platinum count should be 1.');
            System.assertEquals(1, summary.tierCounts[1].count, 'Gold count should be 1.');
            System.assertEquals(1, summary.tierCounts[2].count, 'Silver count should be 1.');
            System.assertEquals(0, summary.tierCounts[3].count, 'Bronze count should be 0.');
            System.assertEquals(2, summary.platformFollowers.size(), 'Instagram and YouTube should be returned.');
            System.assertEquals('Instagram', summary.platformFollowers[0].label);
            System.assertEquals(140000, summary.platformFollowers[0].value);
        }
    }

    @isTest
    static void testLeaderboardFiltersSearchAndSorting() {
        User adminUser = InfluenceIQTestDataFactory.getAdminUser();

        System.runAs(adminUser) {
            Test.startTest();
            List<InfluenceIQDashboardController.LeaderboardRow> allDesc =
                InfluenceIQDashboardController.getLeaderboard('All', 'All', null, 'DESC', 50);
            List<InfluenceIQDashboardController.LeaderboardRow> allAsc =
                InfluenceIQDashboardController.getLeaderboard(null, null, '', 'ASC', 50);
            List<InfluenceIQDashboardController.LeaderboardRow> fitnessOnly =
                InfluenceIQDashboardController.getLeaderboard('Fitness', null, null, 'DESC', 50);
            List<InfluenceIQDashboardController.LeaderboardRow> goldOnly =
                InfluenceIQDashboardController.getLeaderboard(null, 'Gold', null, 'DESC', 50);
            List<InfluenceIQDashboardController.LeaderboardRow> searchMatch =
                InfluenceIQDashboardController.getLeaderboard(null, null, 'gamma', 'DESC', 50);
            List<InfluenceIQDashboardController.LeaderboardRow> noMatch =
                InfluenceIQDashboardController.getLeaderboard('Gaming', null, 'nonexistent', 'DESC', 50);
            Test.stopTest();

            System.assertEquals(3, allDesc.size());
            System.assertEquals('Alpha Fit', allDesc[0].name);
            System.assertEquals(1, allDesc[0].rank);
            System.assertEquals('Gamma Fit', allDesc[2].name);
            System.assertEquals(3, allDesc[2].rank);

            System.assertEquals('Gamma Fit', allAsc[0].name, 'ASC sort should put lowest score first.');
            System.assertEquals(2, fitnessOnly.size());
            System.assertEquals(1, goldOnly.size());
            System.assertEquals('Beta Tech', goldOnly[0].name);
            System.assertEquals(1, searchMatch.size());
            System.assertEquals('Gamma Fit', searchMatch[0].name);
            System.assertEquals(0, noMatch.size());
        }
    }

    @isTest
    static void testGetTrendDataOrgWideAndSingleInfluencer() {
        User adminUser = InfluenceIQTestDataFactory.getAdminUser();

        System.runAs(adminUser) {
            Influencer__c alpha = [SELECT Id FROM Influencer__c WHERE Primary_Handle__c = '@alphafit' LIMIT 1];

            Test.startTest();
            List<InfluenceIQDashboardController.TrendPoint> orgTrend =
                InfluenceIQDashboardController.getTrendData(null, 30);
            List<InfluenceIQDashboardController.TrendPoint> alphaTrend =
                InfluenceIQDashboardController.getTrendData(alpha.Id, 30);
            Test.stopTest();

            System.assertEquals(2, orgTrend.size(), 'Org trend should contain 2 distinct snapshot dates.');
            System.assertEquals(88.00, orgTrend[0].avgScore);
            // On -2 days: avg(92, 76) = 84.00, followers = 160000
            System.assertEquals(84.00, orgTrend[1].avgScore);
            System.assertEquals(160000, orgTrend[1].totalFollowers);

            System.assertEquals(2, alphaTrend.size());
            System.assertEquals(92.00, alphaTrend[1].avgScore);
        }
    }

    @isTest
    static void testGetFilterOptions() {
        User adminUser = InfluenceIQTestDataFactory.getAdminUser();

        System.runAs(adminUser) {
            Test.startTest();
            InfluenceIQDashboardController.FilterOptions options =
                InfluenceIQDashboardController.getFilterOptions();
            Test.stopTest();

            System.assertEquals(false, options.niches.isEmpty(), 'Niche options should be populated.');
            System.assertEquals(4, options.tiers.size(), 'Expected 4 tier options.');
        }
    }

    @isTest
    static void testRecalculateScoresSelectedAndAll() {
        User adminUser = InfluenceIQTestDataFactory.getAdminUser();
        ScoringWeightService.clearCache();
        ScoringWeightService.testWeightOverrides = defaultTestWeights();

        System.runAs(adminUser) {
            Influencer__c alpha = [SELECT Id FROM Influencer__c WHERE Primary_Handle__c = '@alphafit' LIMIT 1];

            Test.startTest();
            InfluenceIQDashboardController.RecalculateResponse selectedRes =
                InfluenceIQDashboardController.recalculateScores(new List<Id>{ alpha.Id });
            InfluenceIQDashboardController.RecalculateResponse allRes =
                InfluenceIQDashboardController.recalculateScores(null);
            Test.stopTest();

            System.assertEquals('QUEUEABLE', selectedRes.mode);
            System.assertNotEquals(null, selectedRes.jobId);
            System.assertEquals('QUEUEABLE', allRes.mode);
            System.assertNotEquals(null, allRes.jobId);
        }
    }

    @isTest
    static void testGetCampaignPerformance() {
        User adminUser = InfluenceIQTestDataFactory.getAdminUser();

        System.runAs(adminUser) {
            Test.startTest();
            List<InfluenceIQDashboardController.CampaignPerformanceRow> perf =
                InfluenceIQDashboardController.getCampaignPerformance();
            Test.stopTest();

            System.assertEquals(2, perf.size(), 'Should return both test campaigns.');
            System.assertEquals('Active Fitness Push', perf[0].name);
            System.assertEquals(1500, perf[0].completedSpend);
            System.assertEquals(4500, perf[0].completedRevenue);
        }
    }
}
