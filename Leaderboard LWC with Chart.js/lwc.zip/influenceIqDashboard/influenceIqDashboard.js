import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getDashboardSummary from '@salesforce/apex/InfluenceIQDashboardController.getDashboardSummary';
import recalculateScores from '@salesforce/apex/InfluenceIQDashboardController.recalculateScores';

const TIER_COLORS = {
    Platinum: '#7c3aed',
    Gold: '#eab308',
    Silver: '#64748b',
    Bronze: '#c2410c'
};

function formatCompact(value) {
    const num = Number(value || 0);
    if (num >= 1000000000) {
        return `${(num / 1000000000).toFixed(1)}B`;
    }
    if (num >= 1000000) {
        return `${(num / 1000000).toFixed(1)}M`;
    }
    if (num >= 1000) {
        return `${(num / 1000).toFixed(1)}K`;
    }
    return num.toLocaleString();
}

export default class InfluenceIqDashboard extends LightningElement {
    @api hideCharts = false;

    summaryResult;
    summary;
    isLoading = true;
    isRecalculating = false;
    errorMessage = '';

    get showEmbeddedCharts() {
        return !this.hideCharts;
    }

    get isBusy() {
        return this.isLoading || this.isRecalculating;
    }

    @wire(getDashboardSummary)
    wiredSummary(result) {
        this.summaryResult = result;
        this.isLoading = false;
        if (result.data) {
            this.summary = result.data;
            this.errorMessage = '';
        } else if (result.error) {
            this.errorMessage = this.extractError(result.error, 'Unable to load dashboard summary.');
        }
    }

    get kpiCards() {
        const s = this.summary || {};
        const totalInfluencers = s.totalInfluencers || 0;
        const avgScore = s.avgScore != null ? Number(s.avgScore).toFixed(1) : '0.0';
        const activeCampaigns = s.activeCampaigns || 0;
        const totalFollowers = s.totalFollowers || 0;
        const totalReach = s.totalReach || 0;

        return [
            {
                key: 'influencers',
                label: 'Total Influencers',
                value: totalInfluencers.toLocaleString(),
                sublabel: 'Active creators',
                tooltip: `${totalInfluencers.toLocaleString()} active influencer records`,
                icon: 'utility:groups',
                iconClass: 'kpi-icon-circle icon-blue'
            },
            {
                key: 'avgScore',
                label: 'Avg Score',
                value: avgScore,
                sublabel: 'Out of 100',
                tooltip: `Average InfluenceIQ weighted score: ${avgScore}`,
                icon: 'utility:metrics',
                iconClass: 'kpi-icon-circle icon-purple'
            },
            {
                key: 'campaigns',
                label: 'Active Campaigns',
                value: activeCampaigns.toLocaleString(),
                sublabel: 'Currently running',
                tooltip: `${activeCampaigns} brand campaigns in Active status`,
                icon: 'utility:campaign',
                iconClass: 'kpi-icon-circle icon-green'
            },
            {
                key: 'followers',
                label: 'Total Followers',
                value: formatCompact(totalFollowers),
                sublabel: 'Combined audience',
                tooltip: `${Number(totalFollowers).toLocaleString()} total followers across active influencers`,
                icon: 'utility:like',
                iconClass: 'kpi-icon-circle icon-amber'
            },
            {
                key: 'reach',
                label: 'Total Reach',
                value: formatCompact(totalReach),
                sublabel: 'Collaboration reach',
                tooltip: `${Number(totalReach).toLocaleString()} cumulative actual reach from collaborations`,
                icon: 'utility:broadcast',
                iconClass: 'kpi-icon-circle icon-teal'
            }
        ];
    }

    get tierRows() {
        const tiers = this.summary && this.summary.tierCounts ? this.summary.tierCounts : [];
        const total = tiers.reduce((sum, item) => sum + (item.count || 0), 0);
        return tiers.map((item) => {
            const count = item.count || 0;
            const pct = total > 0 ? Math.round((count / total) * 100) : 0;
            const lower = (item.label || 'bronze').toLowerCase();
            return {
                label: item.label,
                count,
                percentLabel: `${pct}%`,
                badgeClass: `tier-badge tier-${lower}`,
                barStyle: `width: ${pct}%; background-color: ${TIER_COLORS[item.label] || '#64748b'};`
            };
        });
    }

    get hasTierBreakdown() {
        return this.tierRows.some((row) => row.count > 0);
    }

    get platformRows() {
        const platforms =
            this.summary && this.summary.platformFollowers ? this.summary.platformFollowers : [];
        const total = platforms.reduce((sum, item) => sum + Number(item.value || 0), 0);
        return platforms.map((item) => {
            const followers = Number(item.value || 0);
            const pct = total > 0 ? Math.round((followers / total) * 100) : 0;
            const count = item.count || 0;
            return {
                label: item.label,
                followersFormatted: formatCompact(followers),
                profileLabel: `${count} profile${count === 1 ? '' : 's'}`,
                percentLabel: `${pct}%`,
                barStyle: `width: ${pct}%;`
            };
        });
    }

    get hasPlatformBreakdown() {
        return this.platformRows.length > 0;
    }

    handleRefresh() {
        this.isLoading = true;
        const refreshPromises = [];
        if (this.summaryResult) {
            refreshPromises.push(refreshApex(this.summaryResult));
        }
        const chartComp = this.template.querySelector('[data-id="charts"]');
        if (chartComp && typeof chartComp.refreshAll === 'function') {
            refreshPromises.push(chartComp.refreshAll());
        }
        Promise.all(refreshPromises)
            .catch((error) => {
                this.errorMessage = this.extractError(error, 'Failed to refresh dashboard.');
            })
            .finally(() => {
                this.isLoading = false;
            });
    }

    handleRecalculate() {
        this.isRecalculating = true;
        recalculateScores({ influencerIds: null })
            .then((response) => {
                const msg =
                    response && response.message
                        ? `${response.message} Click Refresh once the background job completes.`
                        : 'Score recalculation job has been started. Click Refresh once complete.';
                this.showToast('Recalculation Started', msg, 'success');
            })
            .catch((error) => {
                const msg = this.extractError(error, 'Unable to start score recalculation.');
                this.errorMessage = msg;
                this.showToast('Recalculation Failed', msg, 'error');
            })
            .finally(() => {
                this.isRecalculating = false;
            });
    }

    showToast(title, message, variant) {
        this.dispatchEvent(
            new ShowToastEvent({
                title,
                message,
                variant
            })
        );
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
