/**
 * @description Bulkified weighted scoring engine for InfluenceIQ.
 *              Calculates normalized 0-100 scores for Engagement Rate, Follower Growth,
 *              Audience Fit, and Campaign ROI using weights and benchmarks loaded from
 *              Scoring_Weight__mdt via ScoringWeightService.
 */
public with sharing class InfluencerScoringService {
    public static final String TIER_PLATINUM = 'Platinum';
    public static final String TIER_GOLD = 'Gold';
    public static final String TIER_SILVER = 'Silver';
    public static final String TIER_BRONZE = 'Bronze';

    private static final String COLLAB_STATUS_COMPLETED = 'Completed';

    /**
     * @description Summary of a scoring execution, useful for async logging and UI feedback.
     */
    public class ScoringResult {
        public Integer processedCount { get; set; }
        public Integer updatedCount { get; set; }
        public Integer snapshotCount { get; set; }
        public List<String> errors { get; set; }

        public ScoringResult() {
            this.processedCount = 0;
            this.updatedCount = 0;
            this.snapshotCount = 0;
            this.errors = new List<String>();
        }
    }

    /**
     * @description Recalculates scores for the specified influencers without creating snapshots.
     * @param influencerIds Set of Influencer__c record IDs to score.
     * @return ScoringResult summarizing updates and any DML errors.
     */
    public static ScoringResult scoreInfluencers(Set<Id> influencerIds) {
        return scoreInfluencers(influencerIds, false);
    }

    /**
     * @description Recalculates scores for the specified influencers and optionally creates
     *              point-in-time Metric_Snapshot__c records.
     * @param influencerIds Set of Influencer__c record IDs to score.
     * @param createSnapshots True to insert a new Metric_Snapshot__c record per scored influencer.
     * @return ScoringResult summarizing updates, snapshots, and any DML errors.
     */
    public static ScoringResult scoreInfluencers(Set<Id> influencerIds, Boolean createSnapshots) {
        ScoringResult result = new ScoringResult();
        if (influencerIds == null || influencerIds.isEmpty()) {
            return result;
        }

        // Load and validate active metadata weights (throws ScoringConfigException if invalid)
        Map<String, ScoringWeightService.WeightConfig> weights = ScoringWeightService.getActiveWeights();

        // Bulk SOQL queries (zero SOQL inside loops)
        Map<Id, Influencer__c> influencersById = new Map<Id, Influencer__c>(
            [
                SELECT
                    Id,
                    Name,
                    Active__c,
                    Total_Followers__c,
                    Avg_Engagement_Rate__c,
                    Follower_Growth_Rate__c,
                    Audience_Fit_Score__c,
                    Avg_Campaign_ROI__c
                FROM Influencer__c
                WHERE Id IN :influencerIds
                WITH USER_MODE
            ]
        );

        if (influencersById.isEmpty()) {
            return result;
        }

        Set<Id> validIds = influencersById.keySet();
        Map<Id, List<Social_Profile__c>> profilesByInfluencer = queryProfilesByInfluencer(validIds);
        Map<Id, List<Metric_Snapshot__c>> snapshotsByInfluencer = querySnapshotsByInfluencer(validIds);
        Map<Id, List<Collaboration__c>> collabsByInfluencer = queryCompletedCollabsByInfluencer(validIds);

        Datetime scoredAt = System.now();
        Date todayDate = Date.today();
        List<Influencer__c> influencersToUpdate = new List<Influencer__c>();
        List<Metric_Snapshot__c> snapshotsToInsert = new List<Metric_Snapshot__c>();

        for (Influencer__c inf : influencersById.values()) {
            List<Social_Profile__c> profiles = profilesByInfluencer.get(inf.Id);
            List<Metric_Snapshot__c> snapshots = snapshotsByInfluencer.get(inf.Id);
            List<Collaboration__c> completedCollabs = collabsByInfluencer.get(inf.Id);

            // 1. Raw metric calculations from related records
            Decimal rawEngagementRate = calculateAverageEngagementRate(profiles);
            Decimal rawFollowerGrowth = calculateFollowerGrowthRate(snapshots);
            Decimal rawAudienceFit = calculateAudienceFit(profiles, inf.Audience_Fit_Score__c);
            Decimal rawCampaignROI = calculateCampaignROI(completedCollabs);

            // 2. Normalize each metric to 0-100 using Max_Benchmark__c from Custom Metadata
            Decimal engagementScore = normalizeWithConfig(
                rawEngagementRate,
                weights.get(ScoringWeightService.KEY_ENGAGEMENT_RATE)
            );
            Decimal growthScore = normalizeWithConfig(
                rawFollowerGrowth,
                weights.get(ScoringWeightService.KEY_FOLLOWER_GROWTH)
            );
            Decimal audienceFitScore = normalizeWithConfig(
                rawAudienceFit,
                weights.get(ScoringWeightService.KEY_AUDIENCE_FIT)
            );
            Decimal roiScore = normalizeWithConfig(
                rawCampaignROI,
                weights.get(ScoringWeightService.KEY_CAMPAIGN_ROI)
            );

            // 3. Weighted composite score
            Decimal compositeScore = calculateWeightedScore(
                engagementScore,
                growthScore,
                audienceFitScore,
                roiScore,
                weights
            );

            // 4. Tier assignment
            String tier = assignTier(compositeScore);

            influencersToUpdate.add(
                new Influencer__c(
                    Id = inf.Id,
                    Avg_Engagement_Rate__c = roundTwo(rawEngagementRate),
                    Follower_Growth_Rate__c = roundTwo(rawFollowerGrowth),
                    Avg_Campaign_ROI__c = roundTwo(rawCampaignROI),
                    Engagement_Score__c = engagementScore,
                    Growth_Score__c = growthScore,
                    Audience_Fit_Score__c = audienceFitScore,
                    ROI_Score__c = roiScore,
                    InfluenceIQ_Score__c = compositeScore,
                    Tier__c = tier,
                    Last_Scored_Date__c = scoredAt
                )
            );

            if (createSnapshots == true) {
                Decimal totalFollowers = inf.Total_Followers__c != null ? inf.Total_Followers__c : 0;
                snapshotsToInsert.add(
                    new Metric_Snapshot__c(
                        Influencer__c = inf.Id,
                        Snapshot_Date__c = todayDate,
                        Follower_Count__c = totalFollowers,
                        Engagement_Rate__c = roundTwo(rawEngagementRate),
                        Audience_Fit_Score__c = audienceFitScore,
                        Campaign_ROI__c = roundTwo(rawCampaignROI),
                        InfluenceIQ_Score__c = compositeScore,
                        Estimated_Reach__c = totalFollowers
                    )
                );
            }
        }

        result.processedCount = influencersToUpdate.size();

        if (!influencersToUpdate.isEmpty()) {
            Database.SaveResult[] updateResults = Database.update(influencersToUpdate, false, AccessLevel.USER_MODE);
            for (Database.SaveResult sr : updateResults) {
                if (sr.isSuccess()) {
                    result.updatedCount++;
                } else {
                    for (Database.Error err : sr.getErrors()) {
                        result.errors.add('Influencer update error (' + sr.getId() + '): ' + err.getMessage());
                    }
                }
            }
        }

        if (createSnapshots == true && !snapshotsToInsert.isEmpty()) {
            Database.SaveResult[] insertResults = Database.insert(snapshotsToInsert, false, AccessLevel.USER_MODE);
            for (Database.SaveResult sr : insertResults) {
                if (sr.isSuccess()) {
                    result.snapshotCount++;
                } else {
                    for (Database.Error err : sr.getErrors()) {
                        result.errors.add('Snapshot insert error: ' + err.getMessage());
                    }
                }
            }
        }

        return result;
    }

    /**
     * @description Normalizes a raw metric value to a 0-100 scale using the formula:
     *              MIN((Actual Value / Max Benchmark) * 100, 100).
     *              Safely returns 0 when actual value or benchmark is null, zero, or negative.
     * @param actualValue Raw metric value.
     * @param maxBenchmark Configured Max_Benchmark__c value representing 100 points.
     * @return Normalized score between 0.00 and 100.00.
     */
    public static Decimal normalizeScore(Decimal actualValue, Decimal maxBenchmark) {
        if (actualValue == null || actualValue <= 0 || maxBenchmark == null || maxBenchmark <= 0) {
            return 0.00;
        }
        Decimal normalized = (actualValue / maxBenchmark) * 100;
        Decimal capped = (normalized > 100) ? 100 : normalized;
        return capped.setScale(2, RoundingMode.HALF_UP);
    }

    /**
     * @description Maps a composite InfluenceIQ score (0-100) to its performance tier.
     *              Platinum: 85-100 | Gold: 70-84.99 | Silver: 50-69.99 | Bronze: below 50.
     * @param score Weighted composite score.
     * @return Tier picklist label.
     */
    public static String assignTier(Decimal score) {
        if (score == null) {
            return TIER_BRONZE;
        }
        if (score >= 85) {
            return TIER_PLATINUM;
        }
        if (score >= 70) {
            return TIER_GOLD;
        }
        if (score >= 50) {
            return TIER_SILVER;
        }
        return TIER_BRONZE;
    }

    private static Decimal normalizeWithConfig(
        Decimal actualValue,
        ScoringWeightService.WeightConfig config
    ) {
        if (config == null) {
            return 0.00;
        }
        return normalizeScore(actualValue, config.maxBenchmark);
    }

    private static Decimal calculateWeightedScore(
        Decimal engagementScore,
        Decimal growthScore,
        Decimal audienceFitScore,
        Decimal roiScore,
        Map<String, ScoringWeightService.WeightConfig> weights
    ) {
        Decimal engWeight = getWeightValue(weights, ScoringWeightService.KEY_ENGAGEMENT_RATE);
        Decimal growthWeight = getWeightValue(weights, ScoringWeightService.KEY_FOLLOWER_GROWTH);
        Decimal fitWeight = getWeightValue(weights, ScoringWeightService.KEY_AUDIENCE_FIT);
        Decimal roiWeight = getWeightValue(weights, ScoringWeightService.KEY_CAMPAIGN_ROI);

        Decimal total =
            (engagementScore * engWeight) +
            (growthScore * growthWeight) +
            (audienceFitScore * fitWeight) +
            (roiScore * roiWeight);

        if (total < 0) {
            return 0.00;
        }
        Decimal capped = (total > 100) ? 100 : total;
        return capped.setScale(2, RoundingMode.HALF_UP);
    }

    private static Decimal getWeightValue(
        Map<String, ScoringWeightService.WeightConfig> weights,
        String metricKey
    ) {
        ScoringWeightService.WeightConfig cfg = weights.get(metricKey);
        return (cfg != null && cfg.weight != null) ? cfg.weight : 0;
    }

    private static Decimal calculateAverageEngagementRate(List<Social_Profile__c> profiles) {
        if (profiles == null || profiles.isEmpty()) {
            return 0.00;
        }
        Decimal sum = 0;
        Integer count = 0;
        for (Social_Profile__c profile : profiles) {
            if (profile.Engagement_Rate__c != null) {
                sum += profile.Engagement_Rate__c;
                count++;
            }
        }
        return (count > 0) ? (sum / count) : 0.00;
    }

    private static Decimal calculateFollowerGrowthRate(List<Metric_Snapshot__c> snapshots) {
        if (snapshots == null || snapshots.size() < 2) {
            return 0.00;
        }

        // Prefer influencer-level snapshots (Social_Profile__c == null) when available
        List<Metric_Snapshot__c> targetSnapshots = new List<Metric_Snapshot__c>();
        for (Metric_Snapshot__c snap : snapshots) {
            if (snap.Social_Profile__c == null && snap.Follower_Count__c != null) {
                targetSnapshots.add(snap);
            }
        }
        if (targetSnapshots.size() < 2) {
            targetSnapshots = new List<Metric_Snapshot__c>();
            for (Metric_Snapshot__c snap : snapshots) {
                if (snap.Follower_Count__c != null) {
                    targetSnapshots.add(snap);
                }
            }
        }
        if (targetSnapshots.size() < 2) {
            return 0.00;
        }

        // Snapshots are queried ordered by Snapshot_Date__c ASC, CreatedDate ASC
        Decimal earliestFollowers = targetSnapshots[0].Follower_Count__c;
        Decimal latestFollowers = targetSnapshots[targetSnapshots.size() - 1].Follower_Count__c;

        if (earliestFollowers == null || earliestFollowers <= 0 || latestFollowers == null) {
            return 0.00;
        }

        return ((latestFollowers - earliestFollowers) / earliestFollowers) * 100;
    }

    private static Decimal calculateAudienceFit(
        List<Social_Profile__c> profiles,
        Decimal fallbackInfluencerFit
    ) {
        if (profiles != null && !profiles.isEmpty()) {
            Decimal sum = 0;
            Integer count = 0;
            for (Social_Profile__c profile : profiles) {
                if (profile.Audience_Fit_Score__c != null) {
                    sum += profile.Audience_Fit_Score__c;
                    count++;
                }
            }
            if (count > 0) {
                return sum / count;
            }
        }
        return (fallbackInfluencerFit != null) ? fallbackInfluencerFit : 0.00;
    }

    /**
     * @description Calculates portfolio Campaign ROI (%) from completed collaborations
     *              that have a positive Agreed_Fee__c and recorded Revenue_Generated__c.
     *              Uses: ((Total Revenue - Total Agreed Fees) / Total Agreed Fees) * 100.
     */
    private static Decimal calculateCampaignROI(List<Collaboration__c> completedCollabs) {
        if (completedCollabs == null || completedCollabs.isEmpty()) {
            return 0.00;
        }

        Decimal totalSpend = 0;
        Decimal totalRevenue = 0;
        for (Collaboration__c collab : completedCollabs) {
            if (
                collab.Agreed_Fee__c != null &&
                collab.Agreed_Fee__c > 0 &&
                collab.Revenue_Generated__c != null
            ) {
                totalSpend += collab.Agreed_Fee__c;
                totalRevenue += collab.Revenue_Generated__c;
            }
        }

        if (totalSpend <= 0) {
            return 0.00;
        }

        return ((totalRevenue - totalSpend) / totalSpend) * 100;
    }

    private static Map<Id, List<Social_Profile__c>> queryProfilesByInfluencer(Set<Id> influencerIds) {
        Map<Id, List<Social_Profile__c>> grouped = new Map<Id, List<Social_Profile__c>>();
        for (Social_Profile__c profile : [
            SELECT Id, Influencer__c, Followers__c, Engagement_Rate__c, Audience_Fit_Score__c, Active__c
            FROM Social_Profile__c
            WHERE Influencer__c IN :influencerIds AND Active__c = true
            WITH USER_MODE
        ]) {
            if (!grouped.containsKey(profile.Influencer__c)) {
                grouped.put(profile.Influencer__c, new List<Social_Profile__c>());
            }
            grouped.get(profile.Influencer__c).add(profile);
        }
        return grouped;
    }

    private static Map<Id, List<Metric_Snapshot__c>> querySnapshotsByInfluencer(Set<Id> influencerIds) {
        Map<Id, List<Metric_Snapshot__c>> grouped = new Map<Id, List<Metric_Snapshot__c>>();
        for (Metric_Snapshot__c snap : [
            SELECT Id, Influencer__c, Social_Profile__c, Snapshot_Date__c, Follower_Count__c
            FROM Metric_Snapshot__c
            WHERE Influencer__c IN :influencerIds
            WITH USER_MODE
            ORDER BY Snapshot_Date__c ASC, CreatedDate ASC
        ]) {
            if (!grouped.containsKey(snap.Influencer__c)) {
                grouped.put(snap.Influencer__c, new List<Metric_Snapshot__c>());
            }
            grouped.get(snap.Influencer__c).add(snap);
        }
        return grouped;
    }

    private static Map<Id, List<Collaboration__c>> queryCompletedCollabsByInfluencer(Set<Id> influencerIds) {
        Map<Id, List<Collaboration__c>> grouped = new Map<Id, List<Collaboration__c>>();
        for (Collaboration__c collab : [
            SELECT Id, Influencer__c, Status__c, Agreed_Fee__c, Revenue_Generated__c, ROI__c
            FROM Collaboration__c
            WHERE Influencer__c IN :influencerIds AND Status__c = :COLLAB_STATUS_COMPLETED
            WITH USER_MODE
        ]) {
            if (!grouped.containsKey(collab.Influencer__c)) {
                grouped.put(collab.Influencer__c, new List<Collaboration__c>());
            }
            grouped.get(collab.Influencer__c).add(collab);
        }
        return grouped;
    }

    private static Decimal roundTwo(Decimal value) {
        if (value == null) {
            return 0.00;
        }
        return value.setScale(2, RoundingMode.HALF_UP);
    }
}
