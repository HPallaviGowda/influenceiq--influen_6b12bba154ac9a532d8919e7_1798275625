/**
 * @description Service class for loading and validating configurable influencer
 *              scoring weights from the Scoring_Weight__mdt Custom Metadata Type.
 *              No scoring weights are hardcoded in Apex.
 */
public with sharing class ScoringWeightService {
    public static final String KEY_ENGAGEMENT_RATE = 'ENGAGEMENT_RATE';
    public static final String KEY_FOLLOWER_GROWTH = 'FOLLOWER_GROWTH';
    public static final String KEY_AUDIENCE_FIT = 'AUDIENCE_FIT';
    public static final String KEY_CAMPAIGN_ROI = 'CAMPAIGN_ROI';

    private static final Decimal EXPECTED_TOTAL_WEIGHT = 1.00;
    private static final Decimal WEIGHT_TOLERANCE = 0.0001;

    private static Map<String, WeightConfig> cachedWeights;

    @TestVisible
    private static List<WeightConfig> testWeightOverrides;

    /**
     * @description Exception thrown when Scoring_Weight__mdt configuration is missing or invalid.
     */
    public class ScoringConfigException extends Exception {
    }

    /**
     * @description Immutable-style data transfer object representing a single Scoring_Weight__mdt record.
     */
    public class WeightConfig {
        public String metricKey { get; set; }
        public String label { get; set; }
        public Decimal weight { get; set; }
        public Decimal maxBenchmark { get; set; }
        public Boolean active { get; set; }
        public String description { get; set; }

        public WeightConfig(
            String metricKey,
            String label,
            Decimal weight,
            Decimal maxBenchmark,
            Boolean active,
            String description
        ) {
            this.metricKey = metricKey;
            this.label = label;
            this.weight = weight;
            this.maxBenchmark = maxBenchmark;
            this.active = active;
            this.description = description;
        }
    }

    /**
     * @description Loads active scoring weights from Scoring_Weight__mdt, validates that
     *              weights are valid and sum to 1.00, and caches the result for the transaction.
     * @return Map keyed by uppercase Metric_Key__c containing WeightConfig entries.
     */
    public static Map<String, WeightConfig> getActiveWeights() {
        if (cachedWeights != null && testWeightOverrides == null) {
            return cachedWeights;
        }

        List<WeightConfig> rawConfigs = (testWeightOverrides != null)
            ? testWeightOverrides
            : queryMetadataRecords();

        Map<String, WeightConfig> activeMap = buildValidatedWeightMap(rawConfigs);

        if (testWeightOverrides == null) {
            cachedWeights = activeMap;
        }

        return activeMap;
    }

    /**
     * @description Convenience helper returning a single active WeightConfig by metric key.
     * @param metricKey Metric_Key__c identifier (case-insensitive).
     * @return WeightConfig or null if not found.
     */
    public static WeightConfig getWeightConfig(String metricKey) {
        if (String.isBlank(metricKey)) {
            return null;
        }
        Map<String, WeightConfig> activeMap = getActiveWeights();
        return activeMap.get(metricKey.trim().toUpperCase());
    }

    /**
     * @description Calculates the sum of weights across the provided configurations.
     * @param configs Map of WeightConfig records.
     * @return Total weight rounded to 4 decimal places.
     */
    public static Decimal calculateTotalWeight(Map<String, WeightConfig> configs) {
        Decimal total = 0;
        if (configs == null || configs.isEmpty()) {
            return total;
        }
        for (WeightConfig cfg : configs.values()) {
            if (cfg != null && cfg.weight != null) {
                total += cfg.weight;
            }
        }
        return total.setScale(4, RoundingMode.HALF_UP);
    }

    /**
     * @description Validates that the configured weights are present, non-negative, and total 1.00.
     * @param configs Map of WeightConfig records to validate.
     */
    public static void validateTotalWeight(Map<String, WeightConfig> configs) {
        if (configs == null || configs.isEmpty()) {
            throw new ScoringConfigException(
                'No active Scoring_Weight__mdt records were found. Configure scoring weights totaling 1.00.'
            );
        }

        Decimal totalWeight = calculateTotalWeight(configs);
        if ((totalWeight - EXPECTED_TOTAL_WEIGHT).abs() > WEIGHT_TOLERANCE) {
            throw new ScoringConfigException(
                'Active Scoring_Weight__mdt weights must total 1.00 (100%). Current total: ' +
                String.valueOf(totalWeight)
            );
        }
    }

    /**
     * @description Clears cached scoring weights for the current transaction.
     */
    @TestVisible
    private static void clearCache() {
        cachedWeights = null;
        testWeightOverrides = null;
    }

    private static List<WeightConfig> queryMetadataRecords() {
        List<WeightConfig> configs = new List<WeightConfig>();
        for (Scoring_Weight__mdt record : [
            SELECT MasterLabel, Metric_Key__c, Weight__c, Max_Benchmark__c, Active__c, Description__c
            FROM Scoring_Weight__mdt
            WHERE Active__c = true
            WITH SYSTEM_MODE
        ]) {
            configs.add(
                new WeightConfig(
                    record.Metric_Key__c,
                    record.MasterLabel,
                    record.Weight__c,
                    record.Max_Benchmark__c,
                    record.Active__c,
                    record.Description__c
                )
            );
        }
        return configs;
    }

    private static Map<String, WeightConfig> buildValidatedWeightMap(List<WeightConfig> rawConfigs) {
        if (rawConfigs == null || rawConfigs.isEmpty()) {
            throw new ScoringConfigException(
                'No active Scoring_Weight__mdt records were found. Configure scoring weights totaling 1.00.'
            );
        }

        Map<String, WeightConfig> activeMap = new Map<String, WeightConfig>();

        for (WeightConfig cfg : rawConfigs) {
            if (cfg == null || cfg.active != true) {
                continue;
            }
            if (String.isBlank(cfg.metricKey)) {
                throw new ScoringConfigException(
                    'An active Scoring_Weight__mdt record is missing Metric_Key__c.'
                );
            }
            if (cfg.weight == null || cfg.weight < 0) {
                throw new ScoringConfigException(
                    'Scoring_Weight__mdt record "' +
                    cfg.metricKey +
                    '" has a missing or negative Weight__c value.'
                );
            }

            String normalizedKey = cfg.metricKey.trim().toUpperCase();
            if (activeMap.containsKey(normalizedKey)) {
                throw new ScoringConfigException(
                    'Duplicate active Scoring_Weight__mdt Metric_Key__c detected: ' + normalizedKey
                );
            }
            activeMap.put(normalizedKey, cfg);
        }

        validateTotalWeight(activeMap);
        return activeMap;
    }
}
