@isTest(SeeAllData=false)
private class ScoringWeightServiceTest {
    @isTest
    static void testLoadDefaultMetadataWeights() {
        ScoringWeightService.clearCache();

        Test.startTest();
        Map<String, ScoringWeightService.WeightConfig> weights = ScoringWeightService.getActiveWeights();
        Decimal total = ScoringWeightService.calculateTotalWeight(weights);
        Test.stopTest();

        System.assertEquals(4, weights.size(), 'Expected exactly 4 active scoring weight records.');
        System.assertEquals(
            0.30,
            weights.get(ScoringWeightService.KEY_ENGAGEMENT_RATE).weight,
            'Engagement Rate weight should be 0.30.'
        );
        System.assertEquals(
            0.20,
            weights.get(ScoringWeightService.KEY_FOLLOWER_GROWTH).weight,
            'Follower Growth weight should be 0.20.'
        );
        System.assertEquals(
            0.25,
            weights.get(ScoringWeightService.KEY_AUDIENCE_FIT).weight,
            'Audience Fit weight should be 0.25.'
        );
        System.assertEquals(
            0.25,
            weights.get(ScoringWeightService.KEY_CAMPAIGN_ROI).weight,
            'Campaign ROI weight should be 0.25.'
        );
        System.assertEquals(1.0000, total, 'Total active weights must equal 1.00.');
    }

    @isTest
    static void testGetWeightConfigCaseInsensitiveAndBlank() {
        ScoringWeightService.clearCache();

        Test.startTest();
        ScoringWeightService.WeightConfig cfg = ScoringWeightService.getWeightConfig('engagement_rate');
        ScoringWeightService.WeightConfig missing = ScoringWeightService.getWeightConfig('UNKNOWN_KEY');
        ScoringWeightService.WeightConfig blank = ScoringWeightService.getWeightConfig('   ');
        Test.stopTest();

        System.assertNotEquals(null, cfg, 'Lookup should be case-insensitive.');
        System.assertEquals(0.30, cfg.weight, 'Returned config should match Engagement Rate weight.');
        System.assertEquals(null, missing, 'Unknown key should return null.');
        System.assertEquals(null, blank, 'Blank key should return null.');
    }

    @isTest
    static void testInvalidTotalWeightThrowsException() {
        ScoringWeightService.clearCache();
        ScoringWeightService.testWeightOverrides = new List<ScoringWeightService.WeightConfig>{
            new ScoringWeightService.WeightConfig('ENGAGEMENT_RATE', 'Engagement Rate', 0.30, 10, true, ''),
            new ScoringWeightService.WeightConfig('FOLLOWER_GROWTH', 'Follower Growth', 0.20, 25, true, '')
        };

        Boolean threw = false;
        Test.startTest();
        try {
            ScoringWeightService.getActiveWeights();
        } catch (ScoringWeightService.ScoringConfigException ex) {
            threw = true;
            System.assert(
                ex.getMessage().contains('1.00'),
                'Exception message should explain the 1.00 total requirement.'
            );
        }
        Test.stopTest();

        System.assertEquals(true, threw, 'Expected ScoringConfigException when weights do not total 1.00.');
    }

    @isTest
    static void testEmptyMetadataThrowsException() {
        ScoringWeightService.clearCache();
        ScoringWeightService.testWeightOverrides = new List<ScoringWeightService.WeightConfig>();

        Boolean threw = false;
        Test.startTest();
        try {
            ScoringWeightService.getActiveWeights();
        } catch (ScoringWeightService.ScoringConfigException ex) {
            threw = true;
        }
        Test.stopTest();

        System.assertEquals(true, threw, 'Expected ScoringConfigException when no records exist.');
    }

    @isTest
    static void testNegativeWeightAndDuplicateKeyThrowExceptions() {
        ScoringWeightService.clearCache();
        ScoringWeightService.testWeightOverrides = new List<ScoringWeightService.WeightConfig>{
            new ScoringWeightService.WeightConfig('ENGAGEMENT_RATE', 'Engagement Rate', -0.10, 10, true, ''),
            new ScoringWeightService.WeightConfig('FOLLOWER_GROWTH', 'Follower Growth', 1.10, 25, true, '')
        };

        Boolean threwNegative = false;
        try {
            ScoringWeightService.getActiveWeights();
        } catch (ScoringWeightService.ScoringConfigException ex) {
            threwNegative = true;
        }
        System.assertEquals(true, threwNegative, 'Expected exception for negative weight.');

        ScoringWeightService.testWeightOverrides = new List<ScoringWeightService.WeightConfig>{
            new ScoringWeightService.WeightConfig('ENGAGEMENT_RATE', 'ER 1', 0.50, 10, true, ''),
            new ScoringWeightService.WeightConfig('engagement_rate', 'ER 2', 0.50, 10, true, '')
        };

        Boolean threwDuplicate = false;
        try {
            ScoringWeightService.getActiveWeights();
        } catch (ScoringWeightService.ScoringConfigException ex) {
            threwDuplicate = true;
        }
        System.assertEquals(true, threwDuplicate, 'Expected exception for duplicate metric key.');
    }

    @isTest
    static void testValidateBlankMetricKeyAndInactiveRecordSkipped() {
        ScoringWeightService.clearCache();
        ScoringWeightService.testWeightOverrides = new List<ScoringWeightService.WeightConfig>{
            new ScoringWeightService.WeightConfig('', 'Blank Key', 0.25, 10, true, '')
        };

        Boolean threwBlankKey = false;
        try {
            ScoringWeightService.getActiveWeights();
        } catch (ScoringWeightService.ScoringConfigException ex) {
            threwBlankKey = true;
        }
        System.assertEquals(true, threwBlankKey, 'Expected exception for blank Metric_Key__c.');

        ScoringWeightService.testWeightOverrides = new List<ScoringWeightService.WeightConfig>{
            new ScoringWeightService.WeightConfig('ENGAGEMENT_RATE', 'ER', 0.30, 10, true, ''),
            new ScoringWeightService.WeightConfig('FOLLOWER_GROWTH', 'FG', 0.20, 25, true, ''),
            new ScoringWeightService.WeightConfig('AUDIENCE_FIT', 'AF', 0.25, 100, true, ''),
            new ScoringWeightService.WeightConfig('CAMPAIGN_ROI', 'ROI', 0.25, 300, true, ''),
            new ScoringWeightService.WeightConfig('UNUSED_METRIC', 'Unused', 0.50, 100, false, '')
        };

        Map<String, ScoringWeightService.WeightConfig> active = ScoringWeightService.getActiveWeights();
        System.assertEquals(4, active.size(), 'Inactive override record should be skipped.');
        System.assertEquals(1.0000, ScoringWeightService.calculateTotalWeight(active));
    }

    @isTest
    static void testCacheReuseAndValidateNullMap() {
        ScoringWeightService.clearCache();
        Map<String, ScoringWeightService.WeightConfig> firstCall = ScoringWeightService.getActiveWeights();
        Map<String, ScoringWeightService.WeightConfig> secondCall = ScoringWeightService.getActiveWeights();
        System.assertEquals(firstCall.size(), secondCall.size(), 'Cached call should return identical configs.');
        System.assertEquals(0, ScoringWeightService.calculateTotalWeight(null), 'Null map total should be 0.');

        Boolean threwNull = false;
        try {
            ScoringWeightService.validateTotalWeight(null);
        } catch (ScoringWeightService.ScoringConfigException ex) {
            threwNull = true;
        }
        System.assertEquals(true, threwNull, 'Expected exception when validating null map.');
    }
}
