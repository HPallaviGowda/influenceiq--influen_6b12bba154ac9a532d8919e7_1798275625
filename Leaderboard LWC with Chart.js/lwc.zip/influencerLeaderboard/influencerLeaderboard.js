import { LightningElement, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import getFilterOptions from '@salesforce/apex/InfluenceIQDashboardController.getFilterOptions';
import getLeaderboard from '@salesforce/apex/InfluenceIQDashboardController.getLeaderboard';

const DEFAULT_MAX_ROWS = 200;

function formatCompact(value) {
    const num = Number(value || 0);
    if (num >= 1000000) {
        return `${(num / 1000000).toFixed(1)}M`;
    }
    if (num >= 1000) {
        return `${(num / 1000).toFixed(1)}K`;
    }
    return num.toLocaleString();
}

function scoreColor(score) {
    if (score >= 85) {
        return '#7c3aed';
    }
    if (score >= 70) {
        return '#eab308';
    }
    if (score >= 50) {
        return '#64748b';
    }
    return '#c2410c';
}

export default class InfluencerLeaderboard extends NavigationMixin(LightningElement) {
    searchInput = '';
    searchKeyword = '';
    selectedNiche = 'All';
    selectedTier = 'All';
    minScore = '';
    sortDirection = 'DESC';
    maxRows = DEFAULT_MAX_ROWS;

    nicheOptions = [{ label: 'All Niches', value: 'All' }];
    tierOptions = [{ label: 'All Tiers', value: 'All' }];
    rawRows = [];
    isLoading = true;
    errorMessage = '';

    @wire(getFilterOptions)
    wiredOptions({ data, error }) {
        if (data) {
            const niches = (data.niches || []).map((val) => ({ label: val, value: val }));
            const tiers = (data.tiers || []).map((val) => ({ label: val, value: val }));
            this.nicheOptions = [{ label: 'All Niches', value: 'All' }, ...niches];
            this.tierOptions = [{ label: 'All Tiers', value: 'All' }, ...tiers];
        } else if (error) {
            this.errorMessage = this.extractError(error, 'Unable to load filter options.');
        }
    }

    @wire(getLeaderboard, {
        niche: '$selectedNiche',
        tier: '$selectedTier',
        searchKeyword: '$searchKeyword',
        sortDirection: '$sortDirection',
        maxRows: '$maxRows'
    })
    wiredLeaderboard({ data, error }) {
        this.isLoading = false;
        if (data) {
            this.rawRows = data;
            this.errorMessage = '';
        } else if (error) {
            this.rawRows = [];
            this.errorMessage = this.extractError(error, 'Unable to load influencer leaderboard.');
        }
    }

    get sortButtonLabel() {
        return this.sortDirection === 'DESC' ? 'Score: High to Low' : 'Score: Low to High';
    }

    get sortButtonIcon() {
        return this.sortDirection === 'DESC' ? 'utility:arrowdown' : 'utility:arrowup';
    }

    get filteredRows() {
        const minThreshold =
            this.minScore !== '' && this.minScore !== null && !Number.isNaN(Number(this.minScore))
                ? Number(this.minScore)
                : 0;

        return this.rawRows
            .filter((row) => Number(row.influenceIQScore || 0) >= minThreshold)
            .map((row, idx) => {
                const score = Number(row.influenceIQScore || 0);
                const clamped = Math.max(0, Math.min(100, score));
                const tierName = row.tier || 'Unscored';
                const tierClass = row.tier ? row.tier.toLowerCase() : 'none';
                return {
                    ...row,
                    displayRank: idx + 1,
                    followersFormatted: formatCompact(row.totalFollowers),
                    scoreFormatted: score.toFixed(1),
                    scoreBarStyle: `width: ${clamped}%; background-color: ${scoreColor(score)};`,
                    tierLabel: tierName,
                    tierBadgeClass: `tier-badge tier-${tierClass}`
                };
            });
    }

    get hasRows() {
        return this.filteredRows.length > 0;
    }

    handleSearchChange(event) {
        const val = event.target.value || '';
        const trimmed = val.trim();
        this.searchInput = val;
        if (trimmed !== this.searchKeyword) {
            this.searchKeyword = trimmed;
            this.isLoading = true;
        }
    }

    handleNicheChange(event) {
        this.selectedNiche = event.detail.value;
        this.isLoading = true;
    }

    handleTierChange(event) {
        this.selectedTier = event.detail.value;
        this.isLoading = true;
    }

    handleMinScoreChange(event) {
        this.minScore = event.target.value;
    }

    handleToggleSort() {
        this.sortDirection = this.sortDirection === 'DESC' ? 'ASC' : 'DESC';
        this.isLoading = true;
    }

    handleClearFilters() {
        const changedWireParam =
            this.selectedNiche !== 'All' ||
            this.selectedTier !== 'All' ||
            this.searchKeyword !== '' ||
            this.sortDirection !== 'DESC';

        this.searchInput = '';
        this.searchKeyword = '';
        this.selectedNiche = 'All';
        this.selectedTier = 'All';
        this.minScore = '';
        this.sortDirection = 'DESC';

        if (changedWireParam) {
            this.isLoading = true;
        }
    }

    handleOpenRecord(event) {
        event.preventDefault();
        const recId = event.currentTarget.dataset.id;
        if (!recId) {
            return;
        }
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: recId,
                objectApiName: 'Influencer__c',
                actionName: 'view'
            }
        });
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
