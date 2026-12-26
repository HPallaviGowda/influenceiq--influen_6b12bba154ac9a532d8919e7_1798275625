import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getCampaignOptions from '@salesforce/apex/CampaignRecommendationService.getCampaignOptions';
import getTopRecommendations from '@salesforce/apex/CampaignRecommendationService.getTopRecommendations';
import addInfluencerToCampaign from '@salesforce/apex/CampaignRecommendationService.addInfluencerToCampaign';

function formatCurrency(value) {
    const num = Number(value || 0);
    return new Intl.NumberFormat('en-US', {
        style: 'currency',
        currency: 'USD',
        maximumFractionDigits: 0
    }).format(num);
}

export default class CampaignRecommender extends NavigationMixin(LightningElement) {
    @api recordId;

    selectedCampaignId = '';
    campaignSelectOptions = [];
    recommendationsResult;
    recommendationData;

    invitingIds = new Set();
    invitedIds = new Set();
    isOptionsLoading = true;
    isRecsLoading = false;
    errorMessage = '';

    get showCampaignSelector() {
        return !this.recordId;
    }

    get activeCampaignId() {
        return this.recordId || this.selectedCampaignId || undefined;
    }

    get isLoading() {
        return (this.showCampaignSelector && this.isOptionsLoading) || this.isRecsLoading;
    }

    get isBusy() {
        return this.isLoading || this.invitingIds.size > 0;
    }

    get needsCampaignSelection() {
        return !this.activeCampaignId;
    }

    get hasCampaignContext() {
        return Boolean(this.activeCampaignId && this.recommendationData);
    }

    get formattedBudget() {
        return formatCurrency(this.recommendationData ? this.recommendationData.budget : 0);
    }

    get formattedRemainingBudget() {
        return formatCurrency(this.recommendationData ? this.recommendationData.remainingBudget : 0);
    }

    get formattedCostCap() {
        return formatCurrency(this.recommendationData ? this.recommendationData.effectiveCostCap : 0);
    }

    get emptyMessage() {
        return this.recommendationData && this.recommendationData.message
            ? this.recommendationData.message
            : 'No matching influencers fit the selected campaign criteria.';
    }

    @wire(getCampaignOptions)
    wiredCampaignOptions({ data, error }) {
        this.isOptionsLoading = false;
        if (data) {
            this.campaignSelectOptions = data.map((camp) => ({
                label: `${camp.name} (${camp.targetNiche} · ${camp.status})`,
                value: camp.id
            }));
            if (!this.recordId && !this.selectedCampaignId && data.length > 0) {
                this.selectedCampaignId = data[0].id;
                this.isRecsLoading = true;
            }
        } else if (error) {
            this.errorMessage = this.extractError(error, 'Unable to load brand campaigns.');
        }
    }

    @wire(getTopRecommendations, { campaignId: '$activeCampaignId' })
    wiredRecommendations(result) {
        this.recommendationsResult = result;
        this.isRecsLoading = false;
        if (result.data) {
            this.recommendationData = result.data;
            this.errorMessage = '';
        } else if (result.error) {
            this.recommendationData = null;
            this.errorMessage = this.extractError(result.error, 'Unable to load recommendations.');
        }
    }

    get recommendedCards() {
        const list =
            this.recommendationData && this.recommendationData.recommendations
                ? this.recommendationData.recommendations
                : [];
        return list.map((rec) => {
            const isInviting = this.invitingIds.has(rec.influencerId);
            const isInvited = this.invitedIds.has(rec.influencerId);
            const tierName = rec.tier || 'Unscored';
            const tierClass = rec.tier ? rec.tier.toLowerCase() : 'none';
            return {
                ...rec,
                tierLabel: tierName,
                tierBadgeClass: `tier-badge tier-${tierClass}`,
                matchFormatted: Number(rec.matchScore || 0).toFixed(1),
                scoreFormatted: Number(rec.influenceIQScore || 0).toFixed(1),
                engagementFormatted: `${Number(rec.avgEngagementRate || 0).toFixed(1)}%`,
                rateFormatted: formatCurrency(rec.ratePerPost),
                buttonLabel: isInvited ? 'Invited' : isInviting ? 'Inviting...' : 'Invite',
                buttonVariant: isInvited ? 'success' : 'brand',
                buttonIcon: isInvited ? 'utility:check' : 'utility:add',
                buttonDisabled: isInvited || isInviting
            };
        });
    }

    get hasRecommendations() {
        return this.recommendedCards.length > 0;
    }

    handleCampaignChange(event) {
        this.selectedCampaignId = event.detail.value;
        this.invitedIds = new Set();
        this.isRecsLoading = true;
        this.errorMessage = '';
    }

    handleRefresh() {
        if (!this.recommendationsResult) {
            return;
        }
        this.isRecsLoading = true;
        refreshApex(this.recommendationsResult)
            .catch((error) => {
                this.errorMessage = this.extractError(error, 'Failed to refresh recommendations.');
            })
            .finally(() => {
                this.isRecsLoading = false;
            });
    }

    handleInvite(event) {
        const influencerId = event.currentTarget.dataset.id;
        const feeVal = event.currentTarget.dataset.fee;
        const agreedFee = feeVal !== undefined && feeVal !== '' ? Number(feeVal) : null;

        if (!this.activeCampaignId || !influencerId || this.invitedIds.has(influencerId)) {
            return;
        }

        const nextInviting = new Set(this.invitingIds);
        nextInviting.add(influencerId);
        this.invitingIds = nextInviting;

        addInfluencerToCampaign({
            campaignId: this.activeCampaignId,
            influencerId,
            agreedFee
        })
            .then((response) => {
                const nextInvited = new Set(this.invitedIds);
                nextInvited.add(influencerId);
                this.invitedIds = nextInvited;
                this.showToast(
                    'Invitation Created',
                    response && response.message
                        ? response.message
                        : 'Influencer has been invited to the campaign.',
                    'success'
                );
                if (this.recommendationsResult) {
                    return refreshApex(this.recommendationsResult);
                }
                return null;
            })
            .catch((error) => {
                const msg = this.extractError(error, 'Unable to invite influencer.');
                this.errorMessage = msg;
                this.showToast('Invitation Failed', msg, 'error');
            })
            .finally(() => {
                const doneInviting = new Set(this.invitingIds);
                doneInviting.delete(influencerId);
                this.invitingIds = doneInviting;
            });
    }

    handleOpenInfluencer(event) {
        event.preventDefault();
        const infId = event.currentTarget.dataset.id;
        if (!infId) {
            return;
        }
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: infId,
                objectApiName: 'Influencer__c',
                actionName: 'view'
            }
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
