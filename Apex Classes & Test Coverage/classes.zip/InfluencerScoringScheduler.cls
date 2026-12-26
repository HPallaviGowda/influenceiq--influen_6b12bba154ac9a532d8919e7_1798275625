/**
 * @description Schedulable Apex class that automatically launches InfluencerScoringBatch.
 *              Includes helper methods for scheduling a nightly 2:00 AM job and preventing
 *              duplicate active scheduled jobs.
 */
public with sharing class InfluencerScoringScheduler implements Schedulable {
    public static final String DEFAULT_JOB_NAME = 'InfluenceIQ Nightly Scoring';
    public static final String NIGHTLY_2AM_CRON = '0 0 2 * * ?';

    private final Boolean createSnapshots;

    /**
     * @description Default constructor enabling Metric_Snapshot__c creation on scheduled runs.
     */
    public InfluencerScoringScheduler() {
        this(true);
    }

    /**
     * @description Constructs a scheduler with configurable snapshot creation.
     * @param createSnapshots True to create Metric_Snapshot__c records during the batch run.
     */
    public InfluencerScoringScheduler(Boolean createSnapshots) {
        this.createSnapshots = (createSnapshots == true);
    }

    /**
     * @description Starts InfluencerScoringBatch when the scheduled trigger fires.
     * @param sc Schedulable context provided by the Salesforce platform.
     */
    public void execute(SchedulableContext sc) {
        try {
            InfluencerScoringBatch.runBatch(this.createSnapshots, InfluencerScoringBatch.DEFAULT_BATCH_SIZE);
        } catch (Exception ex) {
            System.debug(
                LoggingLevel.ERROR,
                'InfluencerScoringScheduler failed to start batch: ' +
                    ex.getMessage() +
                    '\n' +
                    ex.getStackTraceString()
            );
        }
    }

    /**
     * @description Schedules the nightly 2:00 AM recalculation job using default settings.
     *              Returns the existing job ID if an active job with the same name already exists.
     * @return CronTrigger job ID.
     */
    public static Id scheduleNightly() {
        return scheduleJob(DEFAULT_JOB_NAME, NIGHTLY_2AM_CRON, true);
    }

    /**
     * @description Schedules a recalculation job with duplicate-prevention checks.
     * @param jobName Unique scheduled job name.
     * @param cronExpression Valid Salesforce cron expression.
     * @param createSnapshots True to capture Metric_Snapshot__c records.
     * @return Existing or newly created CronTrigger ID.
     */
    public static Id scheduleJob(String jobName, String cronExpression, Boolean createSnapshots) {
        String effectiveName = String.isNotBlank(jobName) ? jobName.trim() : DEFAULT_JOB_NAME;
        String effectiveCron = String.isNotBlank(cronExpression) ? cronExpression.trim() : NIGHTLY_2AM_CRON;

        List<CronTrigger> existingJobs = getActiveJobsByName(effectiveName);
        if (!existingJobs.isEmpty()) {
            System.debug(
                LoggingLevel.INFO,
                'Scheduled job "' +
                    effectiveName +
                    '" already exists (ID: ' +
                    existingJobs[0].Id +
                    '). Skipping duplicate creation.'
            );
            return existingJobs[0].Id;
        }

        return System.schedule(
            effectiveName,
            effectiveCron,
            new InfluencerScoringScheduler(createSnapshots)
        );
    }

    /**
     * @description Checks whether an active scheduled job with the given name already exists.
     * @param jobName Job name to check.
     * @return True if an active matching CronTrigger exists.
     */
    public static Boolean isAlreadyScheduled(String jobName) {
        String effectiveName = String.isNotBlank(jobName) ? jobName.trim() : DEFAULT_JOB_NAME;
        return !getActiveJobsByName(effectiveName).isEmpty();
    }

    /**
     * @description Aborts any active scheduled jobs matching the specified name.
     * @param jobName Job name to abort.
     * @return Number of aborted jobs.
     */
    public static Integer abortExistingJobs(String jobName) {
        String effectiveName = String.isNotBlank(jobName) ? jobName.trim() : DEFAULT_JOB_NAME;
        List<CronTrigger> existingJobs = getActiveJobsByName(effectiveName);
        Integer abortedCount = 0;

        for (CronTrigger job : existingJobs) {
            System.abortJob(job.Id);
            abortedCount++;
        }
        return abortedCount;
    }

    private static List<CronTrigger> getActiveJobsByName(String jobName) {
        return [
            SELECT Id, CronExpression, State, NextFireTime
            FROM CronTrigger
            WHERE
                CronJobDetail.Name = :jobName
                AND State IN ('WAITING', 'ACQUIRED', 'EXECUTING', 'BLOCKED')
            WITH SYSTEM_MODE
            LIMIT 10
        ];
    }
}
