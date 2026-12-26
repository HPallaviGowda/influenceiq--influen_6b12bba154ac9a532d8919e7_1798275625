@isTest(SeeAllData=false)
private class CampaignRecommendationServiceTest {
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

        Brand_Campaign__c fitCampaign = new Brand_Campaign__c(
            Name = 'Summer Wellness Drive',
            Brand_Name__c = 'VitalityCo',
            Target_Niche__c = 'Fitness',
            Budget__c = 10000,
            Max_Cost_Per_Influencer__c = 2000,
            Status__c = 'Planned'
        );
        Brand_Campaign__c exhaustedCampaign = new Brand_Campaign__c(
            Name = 'Full Budget Campaign',
            Brand_Name__c = 'SpentCo',
            Target_Niche__c = 'Fitness',
            Budget__c = 1000,
            Status__c = 'Active'
        );
        Brand_Campaign__c gamingCampaign = new Brand_Campaign__c(
            Name = 'No Match Gaming Campaign',
            Brand_Name__c = 'PixelPro',
            Target_Niche__c = 'Gaming',
            Budget__c = 5000,
            Status__c = 'Planned'
        );
        insert as system new List<Brand_Campaign__c>{ fitCampaign, exhaustedCampaign, gamingCampaign };

        // 7 eligible Fitness influencers + 1 over budget + 1 wrong niche + 1 already collaborating + 1 inactive
        List<Influencer__c> influencers = new List<Influencer__c>{
            new Influencer__c(Name = 'Fit Creator 1', Primary_Handle__c = '@fit1', Niche__c = 'Fitness', Tier__c = 'Platinum', Active__c = true, InfluenceIQ_Score__c = 95, Avg_Engagement_Rate__c = 9.0, Rate_Per_Post__c = 1500),
            new Influencer__c(Name = 'Fit Creator 2', Primary_Handle__c = '@fit2', Niche__c = 'Fitness', Tier__c = 'Platinum', Active__c = true, InfluenceIQ_Score__c = 90, Avg_Engagement_Rate__c = 8.5, Rate_Per_Post__c = 1000),
            new Influencer__c(Name = 'Fit Creator 3', Primary_Handle__c = '@fit3', Niche__c = 'Fitness', Tier__c = 'Gold', Active__c = true, InfluenceIQ_Score__c = 82, Avg_Engagement_Rate__c = 7.5, Rate_Per_Post__c = 1200),
            new Influencer__c(Name = 'Fit Creator 4', Primary_Handle__c = '@fit4', Niche__c = 'Fitness', Tier__c = 'Gold', Active__c = true, InfluenceIQ_Score__c = 78, Avg_Engagement_Rate__c = 7.0, Rate_Per_Post__c = 1400),
            new Influencer__c(Name = 'Fit Creator 5', Primary_Handle__c = '@fit5', Niche__c = 'Fitness', Tier__c = 'Silver', Active__c = true, InfluenceIQ_Score__c = 68, Avg_Engagement_Rate__c = 6.0, Rate_Per_Post__c = 1100),
            new Influencer__c(Name = 'Fit Creator 6', Primary_Handle__c = '@fit6', Niche__c = 'Fitness', Tier__c = 'Silver', Active__c = true, InfluenceIQ_Score__c = 55, Avg_Engagement_Rate__c = 4.0, Rate_Per_Post__c = 1800),
            new Influencer__c(Name = 'Fit Creator 7', Primary_Handle__c = '@fit7', Niche__c = 'Fitness', Tier__c = 'Bronze', Active__c = true, InfluenceIQ_Score__c = 45, Avg_Engagement_Rate__c = 3.0, Rate_Per_Post__c = 1900),
            new Influencer__c(Name = 'Over Budget Fit', Primary_Handle__c = '@overfit', Niche__c = 'Fitness', Tier__c = 'Platinum', Active__c = true, InfluenceIQ_Score__c = 99, Avg_Engagement_Rate__c = 10.0, Rate_Per_Post__c = 5000),
            new Influencer__c(Name = 'Wrong Niche Tech', Primary_Handle__c = '@tech1', Niche__c = 'Tech', Tier__c = 'Platinum', Active__c = true, InfluenceIQ_Score__c = 99, Avg_Engagement_Rate__c = 10.0, Rate_Per_Post__c = 800),
            new Influencer__c(Name = 'Already Linked Fit', Primary_Handle__c = '@linkedfit', Niche__c = 'Fitness', Tier__c = 'Platinum', Active__c = true, InfluenceIQ_Score__c = 98, Avg_Engagement_Rate__c = 9.5, Rate_Per_Post__c = 1000),
            new Influencer__c(Name = 'Inactive Fit', Primary_Handle__c = '@inactivefit', Niche__c = 'Fitness', Tier__c = 'Platinum', Active__c = false, InfluenceIQ_Score__c = 98, Avg_Engagement_Rate__c = 9.5, Rate_Per_Post__c = 1000)
        };
        insert as system influencers;

        insert as system new List<Collaboration__c>{
            new Collaboration__c(
                Brand_Campaign__c = fitCampaign.Id,
                Influencer__c = influencers[9].Id, // Already Linked Fit
                Status__c = 'Confirmed',
                Agreed_Fee__c = 1000
            ),
            new Collaboration__c(
                Brand_Campaign__c = exhaustedCampaign.Id,
                Influencer__c = influencers[0].Id,
                Status__c = 'Confirmed',
                Agreed_Fee__c = 1000
            )
        };
    }

    @isTest
    static void testTopFiveRecommendationsFilteringAndRanking() {
        User adminUser = InfluenceIQTestDataFactory.getAdminUser();
        ScoringWeightService.clearCache();
        ScoringWeightService.testWeightOverrides = defaultTestWeights();

        System.runAs(adminUser) {
            Brand_Campaign__c camp = [
                SELECT Id
                FROM Brand_Campaign__c
                WHERE Name = 'Summer Wellness Drive'
                LIMIT 1
            ];

            Test.startTest();
            CampaignRecommendationService.RecommendationResult res =
                CampaignRecommendationService.getTopRecommendations(camp.Id);
            Test.stopTest();

            System.assertEquals(5, res.recommendations.size(), 'Should return exactly top 5 influencers.');
            System.assertEquals(9000.00, res.remainingBudget, '10000 - 1000 already spent = 9000.');
            System.assertEquals(2000.00, res.effectiveCostCap, 'Max cost cap should apply.');

            Set<String> returnedHandles = new Set<String>();
            Decimal previousMatchScore = 999;
            for (Integer i = 0; i < res.recommendations.size(); i++) {
                CampaignRecommendationService.RecommendedInfluencer rec = res.recommendations[i];
                System.assertEquals(i + 1, rec.rank);
                System.assertEquals('Fitness', rec.niche);
                System.assert(rec.ratePerPost <= 2000, 'Recommended influencer must fit within cost cap.');
                System.assert(rec.matchScore <= previousMatchScore, 'Results must be sorted descending by matchScore.');
                System.assert(String.isNotBlank(rec.reason), 'Each recommendation must include a reason.');
                previousMatchScore = rec.matchScore;
                returnedHandles.add(rec.primaryHandle);
            }

            System.assertEquals(false, returnedHandles.contains('@overfit'), 'Over-budget creator must be excluded.');
            System.assertEquals(false, returnedHandles.contains('@tech1'), 'Wrong-niche creator must be excluded.');
            System.assertEquals(false, returnedHandles.contains('@linkedfit'), 'Already-linked creator must be excluded.');
            System.assertEquals(false, returnedHandles.contains('@inactivefit'), 'Inactive creator must be excluded.');
        }
    }

    @isTest
    static void testExhaustedBudgetAndNoEligibleMatches() {
        User adminUser = InfluenceIQTestDataFactory.getAdminUser();

        System.runAs(adminUser) {
            Brand_Campaign__c exhausted = [
                SELECT Id
                FROM Brand_Campaign__c
                WHERE Name = 'Full Budget Campaign'
                LIMIT 1
            ];
            Brand_Campaign__c gaming = [
                SELECT Id
                FROM Brand_Campaign__c
                WHERE Name = 'No Match Gaming Campaign'
                LIMIT 1
            ];

            Test.startTest();
            CampaignRecommendationService.RecommendationResult exhaustedRes =
                CampaignRecommendationService.getTopRecommendations(exhausted.Id);
            CampaignRecommendationService.RecommendationResult gamingRes =
                CampaignRecommendationService.getTopRecommendations(gaming.Id);
            Test.stopTest();

            System.assertEquals(0, exhaustedRes.recommendations.size());
            System.assert(exhaustedRes.message.contains('fully allocated'));
            System.assertEquals(0, gamingRes.recommendations.size());
            System.assert(gamingRes.message.contains('No eligible'));
        }
    }

    @isTest
    static void testAddInfluencerToCampaignAndDuplicatePrevention() {
        User adminUser = InfluenceIQTestDataFactory.getAdminUser();

        System.runAs(adminUser) {
            Brand_Campaign__c camp = [
                SELECT Id
                FROM Brand_Campaign__c
                WHERE Name = 'Summer Wellness Drive'
                LIMIT 1
            ];
            Influencer__c inf = [
                SELECT Id, Rate_Per_Post__c
                FROM Influencer__c
                WHERE Primary_Handle__c = '@fit1'
                LIMIT 1
            ];

            Test.startTest();
            CampaignRecommendationService.CollaborationCreationResult created =
                CampaignRecommendationService.addInfluencerToCampaign(camp.Id, inf.Id, null);

            Boolean threwDuplicate = false;
            try {
                CampaignRecommendationService.addInfluencerToCampaign(camp.Id, inf.Id, 1500);
            } catch (AuraHandledException ex) {
                threwDuplicate = true;
                System.assert(ex.getMessage().contains('already has a collaboration'));
            }
            Test.stopTest();

            System.assertNotEquals(null, created.collaborationId);
            System.assertEquals('Invited', created.status);
            System.assertEquals(inf.Rate_Per_Post__c, created.agreedFee, 'Null fee should default to Rate_Per_Post__c.');
            System.assertEquals(true, threwDuplicate, 'Duplicate collaboration must be rejected.');

            Collaboration__c saved = [
                SELECT Status__c, Agreed_Fee__c
                FROM Collaboration__c
                WHERE Id = :created.collaborationId
            ];
            System.assertEquals('Invited', saved.Status__c);
            System.assertEquals(1500, saved.Agreed_Fee__c);
        }
    }

    @isTest
    static void testInvalidInputsThrowAuraHandledException() {
        User adminUser = InfluenceIQTestDataFactory.getAdminUser();

        System.runAs(adminUser) {
            Brand_Campaign__c camp = [SELECT Id FROM Brand_Campaign__c LIMIT 1];
            Influencer__c inf = [SELECT Id FROM Influencer__c LIMIT 1];

            Boolean threwNullCampaign = false;
            try {
                CampaignRecommendationService.getTopRecommendations(null);
            } catch (AuraHandledException ex) {
                threwNullCampaign = true;
            }
            System.assertEquals(true, threwNullCampaign);

            Boolean threwNullAdd = false;
            try {
                CampaignRecommendationService.addInfluencerToCampaign(null, inf.Id, 500);
            } catch (AuraHandledException ex) {
                threwNullAdd = true;
            }
            System.assertEquals(true, threwNullAdd);

            Boolean threwNegativeFee = false;
            try {
                CampaignRecommendationService.addInfluencerToCampaign(camp.Id, inf.Id, -100);
            } catch (AuraHandledException ex) {
                threwNegativeFee = true;
            }
            System.assertEquals(true, threwNegativeFee);
        }
    }

    @isTest
    static void testGetCampaignOptions() {
        User adminUser = InfluenceIQTestDataFactory.getAdminUser();

        System.runAs(adminUser) {
            Test.startTest();
            List<CampaignRecommendationService.CampaignOption> options =
                CampaignRecommendationService.getCampaignOptions();
            Test.stopTest();

            System.assertEquals(3, options.size(), 'Should return all 3 test campaigns.');
            System.assertNotEquals(null, options[0].name);
            System.assertNotEquals(null, options[0].targetNiche);
        }
    }
}
