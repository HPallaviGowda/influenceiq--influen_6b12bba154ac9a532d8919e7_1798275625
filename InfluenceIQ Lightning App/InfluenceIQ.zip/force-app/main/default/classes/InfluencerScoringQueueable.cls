/**
 * @description Queueable Apex job for asynchronous, event-driven or dashboard-triggered
 *              recalculation of InfluenceIQ scores for selected influencers.
 *              Delegates all scoring calculations to InfluencerScoringService.
 */
public with sharing class InfluencerScoringQueueable implements Queueable {
    private final Set<Id> influencerIds;
    private final Boolean createSnapshots;

    @TestVisible
    private static InfluencerScoringService.ScoringResult lastResult;

    @TestVisible
    private static String lastExceptionMessage;

    /**
     * @description Constructs a Queueable job without creating Metric_Snapshot__c records.
     * @param influencerIds Selected Influencer__c record IDs to recalculate.
     */
    public InfluencerScoringQueueable(Set<Id> influencerIds) {
        this(influencerIds, false);
    }

    /**
     * @description Constructs a Queueable job with optional snapshot creation.
     * @param influencerIds Selected Influencer__c record IDs to recalculate.
     * @param createSnapshots True to capture new Metric_Snapshot__c records.
     */
    public InfluencerScoringQueueable(Set<Id> influencerIds, Boolean createSnapshots) {
        this.influencerIds = (influencerIds != null) ? new Set<Id>(influencerIds) : new Set<Id>();
        this.createSnapshots = (createSnapshots == true);
    }

    /**
     * @description Executes the asynchronous scoring calculation safely.
     * @param context Queueable execution context.
     */
    public void execute(QueueableContext context) {
        lastResult = null;
        lastExceptionMessage = null;

        if (this.influencerIds == null || this.influencerIds.isEmpty()) {
            return;
        }

        try {
            InfluencerScoringService.ScoringResult result = InfluencerScoringService.scoreInfluencers(
                this.influencerIds,
                this.createSnapshots
            );
            lastResult = result;

            if (!result.errors.isEmpty()) {
                System.debug(
                    LoggingLevel.ERROR,
                    'InfluencerScoringQueueable completed with ' +
                        result.errors.size() +
                        ' error(s): ' +
                        String.join(result.errors, ' | ')
                );
            } else {
                System.debug(
                    LoggingLevel.INFO,
                    'InfluencerScoringQueueable scored ' +
                        result.updatedCount +
                        ' of ' +
                        result.processedCount +
                        ' influencer(s). Snapshots created: ' +
                        result.snapshotCount
                );
            }
        } catch (Exception ex) {
            lastExceptionMessage = ex.getMessage();
            System.debug(
                LoggingLevel.ERROR,
                'InfluencerScoringQueueable failed: ' + ex.getMessage() + '\n' + ex.getStackTraceString()
            );
        }
    }

    /**
     * @description Safely enqueues scoring for the specified influencers without snapshots.
     * @param influencerIds Set of Influencer__c IDs to recalculate.
     * @return AsyncApexJob ID, or null if input is empty or queueable limit is reached.
     */
    public static Id enqueue(Set<Id> influencerIds) {
        return enqueue(influencerIds, false);
    }

    /**
     * @description Safely enqueues scoring for the specified influencers with governor-limit protection.
     * @param influencerIds Set of Influencer__c IDs to recalculate.
     * @param createSnapshots True to capture new Metric_Snapshot__c records.
     * @return AsyncApexJob ID, or null if input is empty or queueable limit is reached.
     */
    public static Id enqueue(Set<Id> influencerIds, Boolean createSnapshots) {
        if (influencerIds == null || influencerIds.isEmpty()) {
            return null;
        }

        if (Limits.getQueueableJobs() >= Limits.getLimitQueueableJobs()) {
            lastExceptionMessage = 'Queueable job limit reached in the current transaction.';
            System.debug(LoggingLevel.WARN, lastExceptionMessage);
            return null;
        }

        return System.enqueueJob(new InfluencerScoringQueueable(influencerIds, createSnapshots));
    }

    /**
     * @description Dashboard-friendly entry point. Enqueues Queueable scoring when specific
     *              influencers are provided; otherwise starts InfluencerScoringBatch for all active records.
     * @param selectedInfluencerIds Optional subset of Influencer__c IDs (null/empty recalculates all active).
     * @param createSnapshots True to capture new Metric_Snapshot__c records.
     * @return AsyncApexJob ID for the launched job.
     */
    public static Id enqueueFromDashboard(Set<Id> selectedInfluencerIds, Boolean createSnapshots) {
        if (selectedInfluencerIds != null && !selectedInfluencerIds.isEmpty()) {
            return enqueue(selectedInfluencerIds, createSnapshots);
        }
        return InfluencerScoringBatch.runBatch(createSnapshots, InfluencerScoringBatch.DEFAULT_BATCH_SIZE);
    }
}
