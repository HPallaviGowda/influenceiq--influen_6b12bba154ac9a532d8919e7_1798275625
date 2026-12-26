/**
 * @description Aura-enabled controller powering the InfluenceIQ dashboard, leaderboard,
 *              trend visualizations, and on-demand score recalculation actions in LWC.
 *              Uses with sharing and USER_MODE queries for Salesforce security compliance.
 */
public with sharing class InfluenceIQDashboardController {
    private static final Integer DEFAULT_LEADERBOARD_LIMIT = 50;
    private static final Integer MAX_LEADERBOARD_LIMIT = 200;
    private static final Integer DEFAULT_TREND_DAYS = 90;
    private static final Integer MAX_TREND_DAYS = 365;
    private static final Integer MIN_TREND_DAYS = 7;

    private static final List<String> ORDERED_TIERS = new List<String>{
        InfluencerScoringService.TIER_PLATINUM,
        InfluencerScoringService.TIER_GOLD,
        InfluencerScoringService.TIER_SILVER,
        InfluencerScoringService.TIER_BRONZE
    };

    /**
     * @description Top-level KPI and breakdown payload for the dashboard.
     */
    public class DashboardSummary {
        @AuraEnabled public Integer totalInfluencers { get; set; }
        @AuraEnabled public Decimal avgScore { get; set; }
        @AuraEnabled public Integer activeCampaigns { get; set; }
        @AuraEnabled public Decimal totalFollowers { get; set; }
        @AuraEnabled public Decimal totalReach { get; set; }
        @AuraEnabled public List<LabelValue> tierCounts { get; set; }
        @AuraEnabled public List<LabelValue> platformFollowers { get; set; }

        public DashboardSummary() {
            this.totalInfluencers = 0;
            this.avgScore = 0.00;
            this.activeCampaigns = 0;
            this.totalFollowers = 0;
            this.totalReach = 0;
            this.tierCounts = new List<LabelValue>();
            this.platformFollowers = new List<LabelValue>();
        }
    }

    /**
     * @description Generic chart label/value pair for tier and platform breakdowns.
     */
    public class LabelValue {
        @AuraEnabled public String label { get; set; }
        @AuraEnabled public Integer count { get; set; }
        @AuraEnabled public Decimal value { get; set; }

        public LabelValue(String label, Integer count, Decimal value) {
            this.label = label;
            this.count = (count != null) ? count : 0;
            this.value = (value != null) ? value : 0;
        }
    }

    /**
     * @description Single row rendered in the InfluenceIQ leaderboard LWC.
     */
    public class LeaderboardRow {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public Integer rank { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String primaryHandle { get; set; }
        @AuraEnabled public String niche { get; set; }
        @AuraEnabled public String tier { get; set; }
        @AuraEnabled public Decimal totalFollowers { get; set; }
        @AuraEnabled public Decimal avgEngagementRate { get; set; }
        @AuraEnabled public Decimal followerGrowthRate { get; set; }
        @AuraEnabled public Decimal audienceFitScore { get; set; }
        @AuraEnabled public Decimal avgCampaignROI { get; set; }
        @AuraEnabled public Decimal engagementScore { get; set; }
        @AuraEnabled public Decimal growthScore { get; set; }
        @AuraEnabled public Decimal roiScore { get; set; }
        @AuraEnabled public Decimal influenceIQScore { get; set; }
        @AuraEnabled public Decimal ratePerPost { get; set; }
        @AuraEnabled public Datetime lastScoredDate { get; set; }
    }

    /**
     * @description Single date bucket for Chart.js score and follower trend charts.
     */
    public class TrendPoint {
        @AuraEnabled public Date snapshotDate { get; set; }
        @AuraEnabled public String dateLabel { get; set; }
        @AuraEnabled public Decimal avgScore { get; set; }
        @AuraEnabled public Decimal totalFollowers { get; set; }
        @AuraEnabled public Decimal avgEngagementRate { get; set; }
        @AuraEnabled public Integer snapshotCount { get; set; }
    }

    /**
     * @description Available filter dropdown values derived from Salesforce picklist metadata.
     */
    public class FilterOptions {
        @AuraEnabled public List<String> niches { get; set; }
        @AuraEnabled public List<String> tiers { get; set; }

        public FilterOptions() {
            this.niches = new List<String>();
            this.tiers = new List<String>();
        }
    }

    /**
     * @description Single campaign performance row for Chart.js Spend vs Revenue comparisons.
     */
    public class CampaignPerformanceRow {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public Decimal budget { get; set; }
        @AuraEnabled public Decimal completedSpend { get; set; }
        @AuraEnabled public Decimal completedRevenue { get; set; }
        @AuraEnabled public Decimal campaignROI { get; set; }
        @AuraEnabled public Decimal collaborationCount { get; set; }
    }

    /**
     * @description Confirmation payload returned when score recalculation is triggered.
     */
    public class RecalculateResponse {
        @AuraEnabled public Id jobId { get; set; }
        @AuraEnabled public String mode { get; set; }
        @AuraEnabled public String message { get; set; }
    }

    /**
     * @description Returns dashboard KPIs, tier distribution, and platform follower totals.
     *              Total reach reflects summed Collaboration__c.Actual_Reach__c across collaborations.
     */
    @AuraEnabled(cacheable=true)
    public static DashboardSummary getDashboardSummary() {
        DashboardSummary summary = new DashboardSummary();

        // 1. Active influencer KPIs
        List<AggregateResult> infStats = [
            SELECT COUNT(Id) cnt, AVG(InfluenceIQ_Score__c) avgScore, SUM(Total_Followers__c) sumFollowers
            FROM Influencer__c
            WHERE Active__c = true
            WITH USER_MODE
        ];
        if (!infStats.isEmpty()) {
            AggregateResult row = infStats[0];
            summary.totalInfluencers = (row.get('cnt') != null) ? (Integer) row.get('cnt') : 0;
            Decimal avgVal = (Decimal) row.get('avgScore');
            summary.avgScore = (avgVal != null) ? avgVal.setScale(2, RoundingMode.HALF_UP) : 0.00;
            Decimal followerSum = (Decimal) row.get('sumFollowers');
            summary.totalFollowers = (followerSum != null) ? followerSum : 0;
        }

        // 2. Active brand campaigns
        summary.activeCampaigns = [
            SELECT COUNT()
            FROM Brand_Campaign__c
            WHERE Status__c = 'Active'
            WITH USER_MODE
        ];

        // 3. Total actual reach across collaborations
        List<AggregateResult> reachStats = [
            SELECT SUM(Actual_Reach__c) sumReach
            FROM Collaboration__c
            WHERE Actual_Reach__c != null
            WITH USER_MODE
        ];
        if (!reachStats.isEmpty() && reachStats[0].get('sumReach') != null) {
            summary.totalReach = (Decimal) reachStats[0].get('sumReach');
        }

        // 4. Tier counts in deterministic order
        Map<String, Integer> countsByTier = new Map<String, Integer>();
        for (String tier : ORDERED_TIERS) {
            countsByTier.put(tier, 0);
        }
        for (AggregateResult ar : [
            SELECT Tier__c tierName, COUNT(Id) cnt
            FROM Influencer__c
            WHERE Active__c = true AND Tier__c != null
            WITH USER_MODE
            GROUP BY Tier__c
        ]) {
            String tierName = (String) ar.get('tierName');
            countsByTier.put(tierName, (Integer) ar.get('cnt'));
        }
        for (String tier : ORDERED_TIERS) {
            Integer cnt = countsByTier.get(tier);
            summary.tierCounts.add(new LabelValue(tier, cnt, cnt));
        }

        // 5. Platform follower breakdown across active social profiles
        for (AggregateResult ar : [
            SELECT Platform__c platform, COUNT(Id) cnt, SUM(Followers__c) sumFollowers
            FROM Social_Profile__c
            WHERE Active__c = true AND Platform__c != null
            WITH USER_MODE
            GROUP BY Platform__c
            ORDER BY SUM(Followers__c) DESC
        ]) {
            String platform = (String) ar.get('platform');
            Integer cnt = (Integer) ar.get('cnt');
            Decimal followers = (Decimal) ar.get('sumFollowers');
            summary.platformFollowers.add(new LabelValue(platform, cnt, followers));
        }

        return summary;
    }

    /**
     * @description Returns filtered, searched, and score-sorted leaderboard rows.
     *              Uses bind variables with Database.queryWithBinds to prevent SOQL injection.
     */
    @AuraEnabled(cacheable=true)
    public static List<LeaderboardRow> getLeaderboard(
        String niche,
        String tier,
        String searchKeyword,
        String sortDirection,
        Integer maxRows
    ) {
        Integer rowLimit = (maxRows == null || maxRows < 1)
            ? DEFAULT_LEADERBOARD_LIMIT
            : Math.min(maxRows, MAX_LEADERBOARD_LIMIT);

        String orderDir = (sortDirection != null && sortDirection.trim().equalsIgnoreCase('ASC'))
            ? 'ASC'
            : 'DESC';

        List<String> whereClauses = new List<String>{ 'Active__c = true' };
        Map<String, Object> binds = new Map<String, Object>{ 'rowLimit' => rowLimit };

        if (String.isNotBlank(niche) && !niche.trim().equalsIgnoreCase('All')) {
            whereClauses.add('Niche__c = :niche');
            binds.put('niche', niche.trim());
        }

        if (String.isNotBlank(tier) && !tier.trim().equalsIgnoreCase('All')) {
            whereClauses.add('Tier__c = :tier');
            binds.put('tier', tier.trim());
        }

        if (String.isNotBlank(searchKeyword)) {
            String likePattern = '%' + searchKeyword.trim() + '%';
            whereClauses.add('(Name LIKE :likePattern OR Primary_Handle__c LIKE :likePattern)');
            binds.put('likePattern', likePattern);
        }

        String soql =
            'SELECT Id, Name, Primary_Handle__c, Niche__c, Tier__c, Total_Followers__c, ' +
            'Avg_Engagement_Rate__c, Follower_Growth_Rate__c, Audience_Fit_Score__c, Avg_Campaign_ROI__c, ' +
            'Engagement_Score__c, Growth_Score__c, ROI_Score__c, InfluenceIQ_Score__c, ' +
            'Rate_Per_Post__c, Last_Scored_Date__c ' +
            'FROM Influencer__c ' +
            'WHERE ' +
            String.join(whereClauses, ' AND ') +
            ' ORDER BY InfluenceIQ_Score__c ' +
            orderDir +
            ' NULLS LAST, Total_Followers__c DESC ' +
            'LIMIT :rowLimit';

        List<Influencer__c> records = Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);

        List<LeaderboardRow> rows = new List<LeaderboardRow>();
        Integer rank = 1;
        for (Influencer__c inf : records) {
            LeaderboardRow row = new LeaderboardRow();
            row.id = inf.Id;
            row.rank = rank++;
            row.name = inf.Name;
            row.primaryHandle = inf.Primary_Handle__c;
            row.niche = inf.Niche__c;
            row.tier = inf.Tier__c;
            row.totalFollowers = defaultZero(inf.Total_Followers__c);
            row.avgEngagementRate = defaultZero(inf.Avg_Engagement_Rate__c);
            row.followerGrowthRate = defaultZero(inf.Follower_Growth_Rate__c);
            row.audienceFitScore = defaultZero(inf.Audience_Fit_Score__c);
            row.avgCampaignROI = defaultZero(inf.Avg_Campaign_ROI__c);
            row.engagementScore = defaultZero(inf.Engagement_Score__c);
            row.growthScore = defaultZero(inf.Growth_Score__c);
            row.roiScore = defaultZero(inf.ROI_Score__c);
            row.influenceIQScore = defaultZero(inf.InfluenceIQ_Score__c);
            row.ratePerPost = inf.Rate_Per_Post__c;
            row.lastScoredDate = inf.Last_Scored_Date__c;
            rows.add(row);
        }

        return rows;
    }

    /**
     * @description Returns chronological score and follower trend data from Metric_Snapshot__c.
     *              Pass null influencerId for an org-wide daily trend across active influencers.
     */
    @AuraEnabled(cacheable=true)
    public static List<TrendPoint> getTrendData(Id influencerId, Integer maxDays) {
        Integer days = (maxDays == null)
            ? DEFAULT_TREND_DAYS
            : Math.min(Math.max(maxDays, MIN_TREND_DAYS), MAX_TREND_DAYS);
        Date startDate = Date.today().addDays(-days);

        List<AggregateResult> results;
        if (influencerId != null) {
            results = [
                SELECT
                    Snapshot_Date__c snapDate,
                    AVG(InfluenceIQ_Score__c) avgScore,
                    SUM(Follower_Count__c) sumFollowers,
                    AVG(Engagement_Rate__c) avgER,
                    COUNT(Id) cnt
                FROM Metric_Snapshot__c
                WHERE
                    Influencer__c = :influencerId
                    AND Social_Profile__c = null
                    AND Snapshot_Date__c >= :startDate
                WITH USER_MODE
                GROUP BY Snapshot_Date__c
                ORDER BY Snapshot_Date__c ASC
            ];
        } else {
            results = [
                SELECT
                    Snapshot_Date__c snapDate,
                    AVG(InfluenceIQ_Score__c) avgScore,
                    SUM(Follower_Count__c) sumFollowers,
                    AVG(Engagement_Rate__c) avgER,
                    COUNT(Id) cnt
                FROM Metric_Snapshot__c
                WHERE
                    Influencer__r.Active__c = true
                    AND Social_Profile__c = null
                    AND Snapshot_Date__c >= :startDate
                WITH USER_MODE
                GROUP BY Snapshot_Date__c
                ORDER BY Snapshot_Date__c ASC
            ];
        }

        List<TrendPoint> points = new List<TrendPoint>();
        for (AggregateResult ar : results) {
            Date snapDate = (Date) ar.get('snapDate');
            if (snapDate == null) {
                continue;
            }
            TrendPoint point = new TrendPoint();
            point.snapshotDate = snapDate;
            point.dateLabel = String.valueOf(snapDate);
            Decimal avgScore = (Decimal) ar.get('avgScore');
            point.avgScore = (avgScore != null) ? avgScore.setScale(2, RoundingMode.HALF_UP) : 0.00;
            Decimal sumFollowers = (Decimal) ar.get('sumFollowers');
            point.totalFollowers = (sumFollowers != null) ? sumFollowers : 0;
            Decimal avgER = (Decimal) ar.get('avgER');
            point.avgEngagementRate = (avgER != null) ? avgER.setScale(2, RoundingMode.HALF_UP) : 0.00;
            point.snapshotCount = (ar.get('cnt') != null) ? (Integer) ar.get('cnt') : 0;
            points.add(point);
        }

        return points;
    }

    /**
     * @description Returns active picklist values for Niche and Tier filter dropdowns.
     */
    @AuraEnabled(cacheable=true)
    public static FilterOptions getFilterOptions() {
        FilterOptions options = new FilterOptions();

        for (Schema.PicklistEntry entry : Influencer__c.Niche__c.getDescribe().getPicklistValues()) {
            if (entry.isActive()) {
                options.niches.add(entry.getValue());
            }
        }
        for (Schema.PicklistEntry entry : Influencer__c.Tier__c.getDescribe().getPicklistValues()) {
            if (entry.isActive()) {
                options.tiers.add(entry.getValue());
            }
        }

        return options;
    }

    /**
     * @description Returns campaign spend, revenue, and ROI metrics for Chart.js comparisons.
     */
    @AuraEnabled(cacheable=true)
    public static List<CampaignPerformanceRow> getCampaignPerformance() {
        List<CampaignPerformanceRow> rows = new List<CampaignPerformanceRow>();
        for (Brand_Campaign__c camp : [
            SELECT
                Id,
                Name,
                Status__c,
                Budget__c,
                Completed_Spend__c,
                Completed_Revenue__c,
                Campaign_ROI__c,
                Collaboration_Count__c
            FROM Brand_Campaign__c
            WITH USER_MODE
            ORDER BY Completed_Revenue__c DESC NULLS LAST, Budget__c DESC
            LIMIT 10
        ]) {
            CampaignPerformanceRow row = new CampaignPerformanceRow();
            row.id = camp.Id;
            row.name = camp.Name;
            row.status = camp.Status__c;
            row.budget = defaultZero(camp.Budget__c);
            row.completedSpend = defaultZero(camp.Completed_Spend__c);
            row.completedRevenue = defaultZero(camp.Completed_Revenue__c);
            row.campaignROI = camp.Campaign_ROI__c;
            row.collaborationCount = defaultZero(camp.Collaboration_Count__c);
            rows.add(row);
        }
        return rows;
    }

    /**
     * @description Triggers asynchronous score recalculation from the dashboard using
     *              InfluencerScoringQueueable. If no specific IDs are passed and more than
     *              200 active influencers exist, delegates safely to InfluencerScoringBatch.
     */
    @AuraEnabled
    public static RecalculateResponse recalculateScores(List<Id> influencerIds) {
        try {
            Set<Id> targetIds = new Set<Id>();
            if (influencerIds != null) {
                for (Id infId : influencerIds) {
                    if (infId != null) {
                        targetIds.add(infId);
                    }
                }
            }

            RecalculateResponse response = new RecalculateResponse();

            if (!targetIds.isEmpty()) {
                response.jobId = InfluencerScoringQueueable.enqueue(targetIds, false);
                response.mode = 'QUEUEABLE';
                response.message =
                    'Queued score recalculation for ' + targetIds.size() + ' influencer(s).';
                return response;
            }

            List<Influencer__c> activeInfluencers = [
                SELECT Id
                FROM Influencer__c
                WHERE Active__c = true
                WITH USER_MODE
                LIMIT 201
            ];

            if (activeInfluencers.isEmpty()) {
                response.mode = 'NONE';
                response.message = 'No active influencers found to recalculate.';
                return response;
            }

            if (activeInfluencers.size() <= 200) {
                for (Influencer__c inf : activeInfluencers) {
                    targetIds.add(inf.Id);
                }
                response.jobId = InfluencerScoringQueueable.enqueue(targetIds, false);
                response.mode = 'QUEUEABLE';
                response.message =
                    'Queued score recalculation for ' + targetIds.size() + ' active influencer(s).';
            } else {
                response.jobId = InfluencerScoringQueueable.enqueueFromDashboard(null, false);
                response.mode = 'BATCH';
                response.message =
                    'Started batch score recalculation for all active influencers.';
            }

            return response;
        } catch (Exception ex) {
            throw buildAuraException('Unable to start score recalculation: ' + ex.getMessage());
        }
    }

    private static Decimal defaultZero(Decimal val) {
        return (val != null) ? val : 0.00;
    }

    private static AuraHandledException buildAuraException(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }
}
