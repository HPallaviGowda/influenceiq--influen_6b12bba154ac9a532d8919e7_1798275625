/**
 * @description Batch Apex job that recalculates InfluenceIQ scores across all active
 *              influencers in chunks of 200 records. Reuses InfluencerScoringService
 *              and preserves progress/error summaries across chunks via Database.Stateful.
 */
public with sharing class InfluencerScoringBatch implements Database.Batchable<SObject>, Database.Stateful {
    public static final Integer DEFAULT_BATCH_SIZE = 200;
    private static final Integer MAX_STORED_ERRORS = 100;

    private final Boolean createSnapshots;

    public Integer totalProcessed = 0;
    public Integer totalUpdated = 0;
    public Integer totalSnapshots = 0;
    public Integer failedChunks = 0;
    public List<String> errorMessages = new List<String>();

    @TestVisible
    private static String lastFinishSummary;

    @TestVisible
    private static Integer lastFailedChunks = 0;

    @TestVisible
    private static Integer lastTotalUpdated = 0;

    @TestVisible
    private static List<String> lastErrors = new List<String>();

    /**
     * @description Default constructor capturing Metric_Snapshot__c records for trend tracking.
     */
    public InfluencerScoringBatch() {
        this(true);
    }

    /**
     * @description Constructs a batch job with configurable snapshot creation.
     * @param createSnapshots True to create Metric_Snapshot__c records for scored influencers.
     */
    public InfluencerScoringBatch(Boolean createSnapshots) {
        this.createSnapshots = (createSnapshots == true);
    }

    /**
     * @description Queries all active Influencer__c records for batch processing.
     * @param bc Batch execution context.
     * @return QueryLocator over active influencers.
     */
    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator(
            [
                SELECT Id
                FROM Influencer__c
                WHERE Active__c = true
                WITH USER_MODE
            ]
        );
    }

    /**
     * @description Scores a single chunk of active influencers without allowing a partial
     *              chunk failure to abort the entire batch job.
     * @param bc Batch execution context.
     * @param scope Chunk of Influencer__c records (default 200).
     */
    public void execute(Database.BatchableContext bc, List<Influencer__c> scope) {
        if (scope == null || scope.isEmpty()) {
            return;
        }

        Set<Id> influencerIds = new Set<Id>();
        for (Influencer__c inf : scope) {
            influencerIds.add(inf.Id);
        }

        try {
            InfluencerScoringService.ScoringResult result = InfluencerScoringService.scoreInfluencers(
                influencerIds,
                this.createSnapshots
            );

            this.totalProcessed += result.processedCount;
            this.totalUpdated += result.updatedCount;
            this.totalSnapshots += result.snapshotCount;

            for (String err : result.errors) {
                recordError(err);
            }
        } catch (Exception ex) {
            this.failedChunks++;
            recordError('Batch chunk failed: ' + ex.getMessage());
            System.debug(
                LoggingLevel.ERROR,
                'InfluencerScoringBatch chunk failed: ' + ex.getMessage() + '\n' + ex.getStackTraceString()
            );
        }
    }

    /**
     * @description Logs a final summary of processed records, updates, snapshots, and errors.
     * @param bc Batch execution context.
     */
    public void finish(Database.BatchableContext bc) {
        String jobId = (bc != null) ? String.valueOf(bc.getJobId()) : 'N/A';
        String summary =
            'InfluencerScoringBatch finished (Job ' +
            jobId +
            '). Processed: ' +
            this.totalProcessed +
            ', Updated: ' +
            this.totalUpdated +
            ', Snapshots: ' +
            this.totalSnapshots +
            ', Failed Chunks: ' +
            this.failedChunks +
            ', Errors: ' +
            this.errorMessages.size();

        lastFinishSummary = summary;
        lastFailedChunks = this.failedChunks;
        lastTotalUpdated = this.totalUpdated;
        lastErrors = new List<String>(this.errorMessages);

        if (this.failedChunks > 0 || !this.errorMessages.isEmpty()) {
            System.debug(
                LoggingLevel.ERROR,
                summary + ' | Details: ' + String.join(this.errorMessages, ' ; ')
            );
        } else {
            System.debug(LoggingLevel.INFO, summary);
        }
    }

    /**
     * @description Convenience helper to launch the batch job with defaults (snapshots enabled, size 200).
     * @return AsyncApexJob ID.
     */
    public static Id runBatch() {
        return runBatch(true, DEFAULT_BATCH_SIZE);
    }

    /**
     * @description Convenience helper to launch the batch job with specified options.
     * @param createSnapshots True to create Metric_Snapshot__c records.
     * @param batchSize Chunk size (clamped safely to 1-200).
     * @return AsyncApexJob ID.
     */
    public static Id runBatch(Boolean createSnapshots, Integer batchSize) {
        Integer effectiveSize = (batchSize == null || batchSize < 1 || batchSize > DEFAULT_BATCH_SIZE)
            ? DEFAULT_BATCH_SIZE
            : batchSize;
        return Database.executeBatch(new InfluencerScoringBatch(createSnapshots), effectiveSize);
    }

    private void recordError(String message) {
        if (String.isBlank(message)) {
            return;
        }
        if (this.errorMessages.size() < MAX_STORED_ERRORS) {
            this.errorMessages.add(message);
        }
    }
}
