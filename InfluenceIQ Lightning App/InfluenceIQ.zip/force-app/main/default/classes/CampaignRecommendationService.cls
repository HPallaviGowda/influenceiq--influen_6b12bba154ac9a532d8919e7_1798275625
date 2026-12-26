/**
 * @description Service and Aura-enabled controller recommending the top five influencers
 *              for a Brand_Campaign__c based on niche match, budget/cost caps, InfluenceIQ score,
 *              engagement rate, and cost efficiency. Also securely creates Invited collaborations
 *              while preventing duplicate links.
 */
public with sharing class CampaignRecommendationService {
    public static final Integer MAX_RECOMMENDATIONS = 5;
    private static final String COLLAB_STATUS_INVITED = 'Invited';

    // Campaign-level ranking blend (underlying InfluenceIQ Score comes from Scoring_Weight__mdt)
    private static final Decimal RANK_WEIGHT_SCORE = 0.50;
    private static final Decimal RANK_WEIGHT_ENGAGEMENT = 0.30;
    private static final Decimal RANK_WEIGHT_COST_EFFICIENCY = 0.20;

    /**
     * @description Top-level payload returned to the campaignRecommender LWC.
     */
    public class RecommendationResult {
        @AuraEnabled public Id campaignId { get; set; }
        @AuraEnabled public String campaignName { get; set; }
        @AuraEnabled public String targetNiche { get; set; }
        @AuraEnabled public Decimal budget { get; set; }
        @AuraEnabled public Decimal maxCostPerInfluencer { get; set; }
        @AuraEnabled public Decimal remainingBudget { get; set; }
        @AuraEnabled public Decimal effectiveCostCap { get; set; }
        @AuraEnabled public List<RecommendedInfluencer> recommendations { get; set; }
        @AuraEnabled public String message { get; set; }

        public RecommendationResult() {
            this.recommendations = new List<RecommendedInfluencer>();
        }
    }

    /**
     * @description Individual recommended influencer card data with match score and explanation.
     */
    public class RecommendedInfluencer {
        @AuraEnabled public Integer rank { get; set; }
        @AuraEnabled public Id influencerId { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String primaryHandle { get; set; }
        @AuraEnabled public String niche { get; set; }
        @AuraEnabled public String tier { get; set; }
        @AuraEnabled public Decimal influenceIQScore { get; set; }
        @AuraEnabled public Decimal avgEngagementRate { get; set; }
        @AuraEnabled public Decimal totalFollowers { get; set; }
        @AuraEnabled public Decimal ratePerPost { get; set; }
        @AuraEnabled public Decimal avgCampaignROI { get; set; }
        @AuraEnabled public Decimal audienceFitScore { get; set; }
        @AuraEnabled public Decimal costEfficiencyScore { get; set; }
        @AuraEnabled public Decimal matchScore { get; set; }
        @AuraEnabled public String reason { get; set; }
    }

    /**
     * @description Lightweight dropdown option for selecting a Brand Campaign in LWC.
     */
    public class CampaignOption {
        @AuraEnabled public Id id { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String brandName { get; set; }
        @AuraEnabled public String targetNiche { get; set; }
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public Decimal budget { get; set; }
    }

    /**
     * @description Confirmation payload returned after adding a recommended influencer to a campaign.
     */
    public class CollaborationCreationResult {
        @AuraEnabled public Id collaborationId { get; set; }
        @AuraEnabled public Id campaignId { get; set; }
        @AuraEnabled public Id influencerId { get; set; }
        @AuraEnabled public String status { get; set; }
        @AuraEnabled public Decimal agreedFee { get; set; }
        @AuraEnabled public String message { get; set; }
    }

    private class RankedCandidate implements Comparable {
        Influencer__c influencer;
        Decimal score;
        Decimal engagementNormalized;
        Decimal rawEfficiency;
        Decimal costEfficiencyNormalized;
        Decimal matchScore;

        public Integer compareTo(Object otherObj) {
            RankedCandidate other = (RankedCandidate) otherObj;
            if (this.matchScore != other.matchScore) {
                return (this.matchScore > other.matchScore) ? -1 : 1;
            }
            if (this.score != other.score) {
                return (this.score > other.score) ? -1 : 1;
            }
            Decimal myRate = (this.influencer.Rate_Per_Post__c != null) ? this.influencer.Rate_Per_Post__c : 0;
            Decimal otherRate = (other.influencer.Rate_Per_Post__c != null)
                ? other.influencer.Rate_Per_Post__c
                : 0;
            if (myRate != otherRate) {
                return (myRate < otherRate) ? -1 : 1;
            }
            return 0;
        }
    }

    /**
     * @description Returns selectable Brand Campaign records for the campaignRecommender selector.
     */
    @AuraEnabled(cacheable=true)
    public static List<CampaignOption> getCampaignOptions() {
        List<CampaignOption> options = new List<CampaignOption>();
        for (Brand_Campaign__c camp : [
            SELECT Id, Name, Brand_Name__c, Target_Niche__c, Status__c, Budget__c
            FROM Brand_Campaign__c
            WITH USER_MODE
            ORDER BY CreatedDate DESC, Name ASC
            LIMIT 200
        ]) {
            CampaignOption opt = new CampaignOption();
            opt.id = camp.Id;
            opt.name = camp.Name;
            opt.brandName = camp.Brand_Name__c;
            opt.targetNiche = camp.Target_Niche__c;
            opt.status = camp.Status__c;
            opt.budget = defaultZero(camp.Budget__c);
            options.add(opt);
        }
        return options;
    }

    /**
     * @description Finds and ranks the top five eligible influencers for the given Brand_Campaign__c.
     * @param campaignId Target Brand_Campaign__c record ID.
     * @return RecommendationResult containing up to 5 ranked influencers and explanations.
     */
    @AuraEnabled(cacheable=true)
    public static RecommendationResult getTopRecommendations(Id campaignId) {
        if (campaignId == null) {
            throw buildAuraException('A valid Brand Campaign ID is required.');
        }

        List<Brand_Campaign__c> campaigns = [
            SELECT
                Id,
                Name,
                Target_Niche__c,
                Budget__c,
                Max_Cost_Per_Influencer__c,
                Target_Min_Score__c,
                Total_Spend__c,
                Status__c
            FROM Brand_Campaign__c
            WHERE Id = :campaignId
            WITH USER_MODE
            LIMIT 1
        ];
        if (campaigns.isEmpty()) {
            throw buildAuraException('Brand Campaign not found or inaccessible.');
        }

        Brand_Campaign__c campaign = campaigns[0];
        RecommendationResult result = new RecommendationResult();
        result.campaignId = campaign.Id;
        result.campaignName = campaign.Name;
        result.targetNiche = campaign.Target_Niche__c;
        result.budget = defaultZero(campaign.Budget__c);
        result.maxCostPerInfluencer = campaign.Max_Cost_Per_Influencer__c;

        Decimal totalSpend = defaultZero(campaign.Total_Spend__c);
        Decimal remainingBudget = result.budget - totalSpend;
        result.remainingBudget = (remainingBudget > 0) ? remainingBudget : 0.00;

        Decimal costCap = result.remainingBudget;
        if (campaign.Max_Cost_Per_Influencer__c != null && campaign.Max_Cost_Per_Influencer__c > 0) {
            costCap = Math.min(result.remainingBudget, campaign.Max_Cost_Per_Influencer__c);
        }
        result.effectiveCostCap = costCap;

        if (costCap <= 0) {
            result.message = 'Campaign budget is fully allocated. Increase the budget to view recommendations.';
            return result;
        }

        // Exclude influencers who already have a collaboration with this campaign
        Set<Id> excludedIds = new Set<Id>();
        for (Collaboration__c collab : [
            SELECT Influencer__c
            FROM Collaboration__c
            WHERE Brand_Campaign__c = :campaign.Id AND Influencer__c != null
            WITH USER_MODE
        ]) {
            excludedIds.add(collab.Influencer__c);
        }

        Decimal minScore = (campaign.Target_Min_Score__c != null && campaign.Target_Min_Score__c > 0)
            ? campaign.Target_Min_Score__c
            : 0.00;

        String targetNiche = campaign.Target_Niche__c;
        List<String> whereClauses = new List<String>{
            'Active__c = true',
            'Niche__c = :targetNiche',
            'Rate_Per_Post__c != null',
            'Rate_Per_Post__c > 0',
            'Rate_Per_Post__c <= :costCap'
        };
        Map<String, Object> binds = new Map<String, Object>{
            'targetNiche' => targetNiche,
            'costCap' => costCap
        };
        if (!excludedIds.isEmpty()) {
            whereClauses.add('Id NOT IN :excludedIds');
            binds.put('excludedIds', excludedIds);
        }
        if (minScore > 0) {
            whereClauses.add('InfluenceIQ_Score__c >= :minScore');
            binds.put('minScore', minScore);
        }

        String eligibleQuery =
            'SELECT Id, Name, Primary_Handle__c, Niche__c, Tier__c, ' +
            'InfluenceIQ_Score__c, Avg_Engagement_Rate__c, Total_Followers__c, ' +
            'Rate_Per_Post__c, Avg_Campaign_ROI__c, Audience_Fit_Score__c ' +
            'FROM Influencer__c ' +
            'WHERE ' +
            String.join(whereClauses, ' AND ') +
            ' LIMIT 500';

        List<Influencer__c> eligible = Database.queryWithBinds(
            eligibleQuery,
            binds,
            AccessLevel.USER_MODE
        );

        if (eligible.isEmpty()) {
            result.message =
                'No eligible ' +
                campaign.Target_Niche__c +
                ' influencers fit within the current budget cap of $' +
                costCap.setScale(2, RoundingMode.HALF_UP) +
                '.';
            return result;
        }

        // Reuse configured engagement benchmark from Custom Metadata via ScoringWeightService
        Decimal engagementBenchmark = getEngagementBenchmark();

        List<RankedCandidate> candidates = new List<RankedCandidate>();
        Decimal maxEfficiency = 0;

        for (Influencer__c inf : eligible) {
            RankedCandidate cand = new RankedCandidate();
            cand.influencer = inf;
            cand.score = defaultZero(inf.InfluenceIQ_Score__c);
            cand.engagementNormalized = InfluencerScoringService.normalizeScore(
                defaultZero(inf.Avg_Engagement_Rate__c),
                engagementBenchmark
            );
            // Cost efficiency = InfluenceIQ score points per $1,000 spent
            cand.rawEfficiency = (inf.Rate_Per_Post__c > 0)
                ? (cand.score / inf.Rate_Per_Post__c) * 1000
                : 0;
            if (cand.rawEfficiency > maxEfficiency) {
                maxEfficiency = cand.rawEfficiency;
            }
            candidates.add(cand);
        }

        for (RankedCandidate cand : candidates) {
            cand.costEfficiencyNormalized = InfluencerScoringService.normalizeScore(
                cand.rawEfficiency,
                maxEfficiency
            );
            cand.matchScore = (
                (cand.score * RANK_WEIGHT_SCORE) +
                (cand.engagementNormalized * RANK_WEIGHT_ENGAGEMENT) +
                (cand.costEfficiencyNormalized * RANK_WEIGHT_COST_EFFICIENCY)
            ).setScale(2, RoundingMode.HALF_UP);
        }

        candidates.sort();

        Integer limitCount = Math.min(candidates.size(), MAX_RECOMMENDATIONS);
        for (Integer i = 0; i < limitCount; i++) {
            RankedCandidate cand = candidates[i];
            Influencer__c inf = cand.influencer;

            RecommendedInfluencer rec = new RecommendedInfluencer();
            rec.rank = i + 1;
            rec.influencerId = inf.Id;
            rec.name = inf.Name;
            rec.primaryHandle = inf.Primary_Handle__c;
            rec.niche = inf.Niche__c;
            rec.tier = inf.Tier__c;
            rec.influenceIQScore = cand.score.setScale(2, RoundingMode.HALF_UP);
            rec.avgEngagementRate = defaultZero(inf.Avg_Engagement_Rate__c).setScale(2, RoundingMode.HALF_UP);
            rec.totalFollowers = defaultZero(inf.Total_Followers__c);
            rec.ratePerPost = inf.Rate_Per_Post__c;
            rec.avgCampaignROI = defaultZero(inf.Avg_Campaign_ROI__c).setScale(2, RoundingMode.HALF_UP);
            rec.audienceFitScore = defaultZero(inf.Audience_Fit_Score__c).setScale(2, RoundingMode.HALF_UP);
            rec.costEfficiencyScore = cand.costEfficiencyNormalized;
            rec.matchScore = cand.matchScore;
            rec.reason = buildReason(inf, cand, costCap);
            result.recommendations.add(rec);
        }

        result.message =
            'Showing top ' +
            result.recommendations.size() +
            ' recommended influencer(s) for ' +
            campaign.Name +
            '.';
        return result;
    }

    /**
     * @description Securely adds a recommended influencer to a campaign by creating a
     *              Collaboration__c record with Status = Invited, preventing duplicates.
     */
    @AuraEnabled
    public static CollaborationCreationResult addInfluencerToCampaign(
        Id campaignId,
        Id influencerId,
        Decimal agreedFee
    ) {
        if (campaignId == null || influencerId == null) {
            throw buildAuraException('Both Brand Campaign ID and Influencer ID are required.');
        }

        if (agreedFee != null && agreedFee < 0) {
            throw buildAuraException('Agreed fee cannot be negative.');
        }

        List<Brand_Campaign__c> campaigns = [
            SELECT Id, Name
            FROM Brand_Campaign__c
            WHERE Id = :campaignId
            WITH USER_MODE
            LIMIT 1
        ];
        if (campaigns.isEmpty()) {
            throw buildAuraException('Brand Campaign not found or inaccessible.');
        }

        List<Influencer__c> influencers = [
            SELECT Id, Name, Rate_Per_Post__c
            FROM Influencer__c
            WHERE Id = :influencerId
            WITH USER_MODE
            LIMIT 1
        ];
        if (influencers.isEmpty()) {
            throw buildAuraException('Influencer not found or inaccessible.');
        }

        List<Collaboration__c> existing = [
            SELECT Id, Status__c
            FROM Collaboration__c
            WHERE Brand_Campaign__c = :campaignId AND Influencer__c = :influencerId
            WITH USER_MODE
            LIMIT 1
        ];
        if (!existing.isEmpty()) {
            throw buildAuraException(
                influencers[0].Name + ' already has a collaboration on ' + campaigns[0].Name + '.'
            );
        }

        Decimal effectiveFee = (agreedFee != null) ? agreedFee : influencers[0].Rate_Per_Post__c;

        Collaboration__c collab = new Collaboration__c(
            Brand_Campaign__c = campaignId,
            Influencer__c = influencerId,
            Status__c = COLLAB_STATUS_INVITED,
            Agreed_Fee__c = effectiveFee,
            Collaboration_Date__c = Date.today()
        );

        try {
            insert as user collab;
            CollaborationCreationResult result = new CollaborationCreationResult();
            result.collaborationId = collab.Id;
            result.campaignId = campaignId;
            result.influencerId = influencerId;
            result.status = COLLAB_STATUS_INVITED;
            result.agreedFee = effectiveFee;
            result.message =
                influencers[0].Name + ' was invited to ' + campaigns[0].Name + '.';
            return result;
        } catch (DmlException ex) {
            throw buildAuraException('Failed to create collaboration: ' + ex.getDmlMessage(0));
        }
    }

    private static Decimal getEngagementBenchmark() {
        try {
            ScoringWeightService.WeightConfig cfg = ScoringWeightService.getWeightConfig(
                ScoringWeightService.KEY_ENGAGEMENT_RATE
            );
            return (cfg != null && cfg.maxBenchmark != null) ? cfg.maxBenchmark : 0.00;
        } catch (ScoringWeightService.ScoringConfigException ex) {
            System.debug(
                LoggingLevel.WARN,
                'Could not load engagement benchmark for recommendations: ' + ex.getMessage()
            );
            return 0.00;
        }
    }

    private static String buildReason(Influencer__c inf, RankedCandidate cand, Decimal costCap) {
        List<String> parts = new List<String>();
        parts.add(inf.Niche__c + ' niche match');

        if (String.isNotBlank(inf.Tier__c)) {
            parts.add(inf.Tier__c + ' tier (' + cand.score.setScale(1, RoundingMode.HALF_UP) + ' score)');
        } else {
            parts.add('Score ' + cand.score.setScale(1, RoundingMode.HALF_UP));
        }

        if (inf.Avg_Engagement_Rate__c != null && inf.Avg_Engagement_Rate__c > 0) {
            parts.add(inf.Avg_Engagement_Rate__c.setScale(1, RoundingMode.HALF_UP) + '% engagement');
        }

        if (inf.Rate_Per_Post__c != null) {
            parts.add(
                '$' +
                    inf.Rate_Per_Post__c.setScale(0, RoundingMode.HALF_UP) +
                    '/post within $' +
                    costCap.setScale(0, RoundingMode.HALF_UP) +
                    ' cap'
            );
        }

        return String.join(parts, ' • ');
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
