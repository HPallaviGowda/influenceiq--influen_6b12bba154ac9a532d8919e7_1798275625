import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import getDashboardSummary from '@salesforce/apex/InfluenceIQDashboardController.getDashboardSummary';
import getTrendData from '@salesforce/apex/InfluenceIQDashboardController.getTrendData';
import getCampaignPerformance from '@salesforce/apex/InfluenceIQDashboardController.getCampaignPerformance';

const TIER_COLORS = ['#7c3aed', '#eab308', '#64748b', '#c2410c'];
const PLATFORM_COLORS = ['#e1306c', '#dc2626', '#111827', '#2563eb', '#0284c7'];

export default class InfluencerScoreChart extends LightningElement {
    @api recordId;

    selectedDays = 90;
    summaryResult;
    trendResult;
    campaignResult;

    summaryData;
    trendData = [];
    campaignData = [];

    isSummaryLoading = true;
    isTrendLoading = true;
    isCampaignLoading = true;
    errorMessage = '';

    get selectedDaysStr() {
        return String(this.selectedDays);
    }

    get dayRangeOptions() {
        return [
            { label: 'Last 30 days', value: '30' },
            { label: 'Last 90 days', value: '90' },
            { label: 'Last 180 days', value: '180' },
            { label: 'Last 365 days', value: '365' }
        ];
    }

    get trendInfluencerId() {
        return this.recordId ? this.recordId : null;
    }

    get showOrgCharts() {
        return !this.recordId;
    }

    get trendCardTitle() {
        return this.recordId ? 'Influencer Score Trend' : 'Average InfluenceIQ Score Trend';
    }

    get halfColClass() {
        return 'slds-col slds-size_1-of-1 slds-large-size_1-of-2 slds-m-bottom_medium';
    }

    get trendColClass() {
        return this.recordId
            ? 'slds-col slds-size_1-of-1 slds-m-bottom_medium'
            : 'slds-col slds-size_1-of-1 slds-large-size_1-of-2 slds-m-bottom_medium';
    }

    get isLoading() {
        return this.isSummaryLoading || this.isTrendLoading || this.isCampaignLoading;
    }

    @wire(getDashboardSummary)
    wiredSummary(result) {
        this.summaryResult = result;
        this.isSummaryLoading = false;
        if (result.data) {
            this.summaryData = result.data;
            this.errorMessage = '';
        } else if (result.error) {
            this.errorMessage = this.extractError(result.error, 'Unable to load tier and platform metrics.');
        }
    }

    @wire(getTrendData, { influencerId: '$trendInfluencerId', maxDays: '$selectedDays' })
    wiredTrend(result) {
        this.trendResult = result;
        this.isTrendLoading = false;
        if (result.data) {
            this.trendData = result.data;
            this.errorMessage = '';
        } else if (result.error) {
            this.errorMessage = this.extractError(result.error, 'Unable to load score trend data.');
        }
    }

    @wire(getCampaignPerformance)
    wiredCampaigns(result) {
        this.campaignResult = result;
        this.isCampaignLoading = false;
        if (result.data) {
            this.campaignData = result.data;
            this.errorMessage = '';
        } else if (result.error) {
            this.errorMessage = this.extractError(result.error, 'Unable to load campaign performance data.');
        }
    }

    @api
    refreshAll() {
        const tasks = [];
        if (this.summaryResult) {
            tasks.push(refreshApex(this.summaryResult));
        }
        if (this.trendResult) {
            tasks.push(refreshApex(this.trendResult));
        }
        if (this.campaignResult) {
            tasks.push(refreshApex(this.campaignResult));
        }
        return Promise.all(tasks);
    }

    handleRangeChange(event) {
        this.selectedDays = parseInt(event.detail.value, 10) || 90;
        this.isTrendLoading = true;
    }

    get tierChartData() {
        const tiers = this.summaryData && this.summaryData.tierCounts ? this.summaryData.tierCounts : [];
        const total = tiers.reduce((sum, item) => sum + (item.count || 0), 0);
        if (total === 0) {
            return null;
        }
        return {
            labels: tiers.map((item) => item.label),
            datasets: [
                {
                    label: 'Influencers',
                    data: tiers.map((item) => item.count || 0),
                    backgroundColor: TIER_COLORS,
                    borderWidth: 2,
                    borderColor: '#ffffff'
                }
            ]
        };
    }

    get tierChartOptions() {
        return {
            plugins: {
                legend: { position: 'bottom' }
            },
            cutout: '58%'
        };
    }

    get trendChartData() {
        if (!this.trendData || this.trendData.length === 0) {
            return null;
        }
        return {
            labels: this.trendData.map((pt) => pt.dateLabel),
            datasets: [
                {
                    label: this.recordId ? 'InfluenceIQ Score' : 'Avg InfluenceIQ Score',
                    data: this.trendData.map((pt) => pt.avgScore || 0),
                    borderColor: '#0176d3',
                    backgroundColor: 'rgba(1, 118, 211, 0.12)',
                    borderWidth: 2.5,
                    pointRadius: 3.5,
                    fill: true,
                    tension: 0.3
                }
            ]
        };
    }

    get trendChartOptions() {
        return {
            plugins: {
                legend: { position: 'bottom' }
            },
            scales: {
                y: {
                    beginAtZero: true,
                    max: 100,
                    title: { display: true, text: 'Score (0–100)' }
                }
            }
        };
    }

    get platformChartData() {
        const platforms =
            this.summaryData && this.summaryData.platformFollowers ? this.summaryData.platformFollowers : [];
        if (platforms.length === 0) {
            return null;
        }
        return {
            labels: platforms.map((item) => item.label),
            datasets: [
                {
                    label: 'Followers',
                    data: platforms.map((item) => item.value || 0),
                    backgroundColor: platforms.map((_, idx) => PLATFORM_COLORS[idx % PLATFORM_COLORS.length]),
                    borderRadius: 6
                }
            ]
        };
    }

    get platformChartOptions() {
        return {
            plugins: {
                legend: { display: false }
            },
            scales: {
                y: {
                    beginAtZero: true,
                    title: { display: true, text: 'Followers' }
                }
            }
        };
    }

    get campaignChartData() {
        if (!this.campaignData || this.campaignData.length === 0) {
            return null;
        }
        const labels = this.campaignData.map((camp) =>
            camp.name && camp.name.length > 18 ? `${camp.name.slice(0, 16)}…` : camp.name
        );
        return {
            labels,
            datasets: [
                {
                    label: 'Completed Spend ($)',
                    data: this.campaignData.map((camp) => camp.completedSpend || 0),
                    backgroundColor: '#64748b',
                    borderRadius: 4
                },
                {
                    label: 'Completed Revenue ($)',
                    data: this.campaignData.map((camp) => camp.completedRevenue || 0),
                    backgroundColor: '#16a34a',
                    borderRadius: 4
                }
            ]
        };
    }

    get campaignChartOptions() {
        return {
            plugins: {
                legend: { position: 'bottom' }
            },
            scales: {
                y: {
                    beginAtZero: true,
                    title: { display: true, text: 'USD ($)' }
                }
            }
        };
    }

    extractError(error, fallback) {
        if (error && error.body && error.body.message) {
            return error.body.message;
        }
        if (error && error.message) {
            return error.message;
        }
        return fallback;
    }
}
