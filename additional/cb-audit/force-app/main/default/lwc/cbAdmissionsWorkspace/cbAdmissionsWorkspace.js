import { LightningElement, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { refreshApex } from '@salesforce/apex';
import getReviewQueue from '@salesforce/apex/CBAdmissionsReviewService.getReviewQueue';
import requestCorrection from '@salesforce/apex/CBAdmissionsReviewService.requestCorrection';
import verifyEvidence from '@salesforce/apex/CBAdmissionsReviewService.verifyEvidence';

export default class CbAdmissionsWorkspace extends NavigationMixin(LightningElement) {
    records = [];
    wiredQueueResult;
    loading = true;
    busy = false;
    error = '';
    message = '';
    correctionOpen = false;
    selectedId = null;
    selectedName = '';
    correctionReason = '';
    correctionDeadline = '';

    @wire(getReviewQueue)
    loadQueue(result) {
        this.wiredQueueResult = result;
        this.loading = false;
        if (result.data) {
            this.records = result.data.map(record => ({
                ...record,
                canReview: record.status === 'Submitted' && !record.evidenceVerified,
                isCorrection: record.status === 'Needs Correction',
                hasSubmittedAt: !!record.submittedAt,
                hasDeadline: !!record.correctionDeadline
            }));
            this.error = '';
        } else if (result.error) {
            this.records = [];
            this.error = this.describe(result.error);
        }
    }

    get hasRecords() { return this.records.length > 0; }
    get isWorking() { return this.loading || this.busy; }

    describe(err) {
        return err?.body?.message || err?.message || 'Operation failed. Check permissions and try again.';
    }

    resetAlerts() {
        this.error = '';
        this.message = '';
    }

    async reload() {
        this.resetAlerts();
        this.loading = true;
        try {
            if (this.wiredQueueResult) await refreshApex(this.wiredQueueResult);
        } catch (e) {
            this.error = this.describe(e);
        } finally {
            this.loading = false;
        }
    }

    openRecord(event) {
        const recordId = event.currentTarget.dataset.id;
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId,
                objectApiName: 'Application__c',
                actionName: 'view'
            }
        });
    }

    startCorrection(event) {
        this.resetAlerts();
        this.selectedId = event.currentTarget.dataset.id;
        this.selectedName = event.currentTarget.dataset.name;
        this.correctionReason = '';
        this.correctionDeadline = '';
        this.correctionOpen = true;
    }

    cancelCorrection() {
        this.correctionOpen = false;
        this.selectedId = null;
    }

    updateReason(event) { this.correctionReason = event.detail.value; }
    updateDeadline(event) { this.correctionDeadline = event.detail.value; }

    async sendCorrection() {
        if (this.busy) return;
        this.resetAlerts();
        const reason = (this.correctionReason || '').trim();
        if (!reason || reason.length > 255) {
            this.error = 'Enter a correction reason (1–255 characters).';
            return;
        }
        const millis = Date.parse(this.correctionDeadline);
        if (!Number.isFinite(millis) || millis <= Date.now()) {
            this.error = 'Choose a future correction deadline.';
            return;
        }
        this.busy = true;
        try {
            const outcome = await requestCorrection({
                applicationId: this.selectedId,
                reason,
                deadline: new Date(millis).toISOString()
            });
            this.cancelCorrection();
            if (this.wiredQueueResult) await refreshApex(this.wiredQueueResult);
            this.message = outcome || 'Correction requested.';
        } catch (e) {
            this.error = this.describe(e);
        } finally {
            this.busy = false;
        }
    }

    async approveEvidence(event) {
        if (this.busy) return;
        this.resetAlerts();
        this.busy = true;
        try {
            const outcome = await verifyEvidence({
                applicationId: event.currentTarget.dataset.id
            });
            if (this.wiredQueueResult) await refreshApex(this.wiredQueueResult);
            this.message = outcome || 'Evidence verified.';
        } catch (e) {
            this.error = this.describe(e);
        } finally {
            this.busy = false;
        }
    }
}