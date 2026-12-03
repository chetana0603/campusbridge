import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import getSummary from '@salesforce/apex/StudentSummaryController.getSummary';
import getMine from '@salesforce/apex/StudentSummaryPortal.getMine';

export default class StudentSummaryCard extends LightningElement {
    @api recordId;
    summary;
    error;
    wiredResult;

    @wire(getSummary, { recordId: '$recordId' })
    wiredSummary(result) {
        this.wiredResult = result;
        const { data, error } = result;
        if (data) {
            this.summary = data;
            this.error = undefined;
        } else if (error) {
            this.error = error.body && error.body.message ? error.body.message : 'The summary could not be loaded.';
            this.summary = undefined;
        }
    }

    // On the portal there is no record page, so the card loads the signed-in student's own summary.
    connectedCallback() {
        if (!this.recordId) {
            getMine()
                .then((data) => { this.summary = data; this.error = undefined; })
                .catch((error) => { this.error = error.body && error.body.message ? error.body.message : 'The summary could not be loaded.'; });
        }
    }

    handleRefresh() {
        return this.recordId ? refreshApex(this.wiredResult) : getMine().then((d) => { this.summary = d; });
    }

    get isLoading() {
        return !this.summary && !this.error;
    }
    get hasEnrolment() {
        return this.summary && this.summary.intake;
    }
    get hasSemester() {
        return this.summary && this.summary.currentSemester !== undefined && this.summary.currentSemester !== null;
    }
    get hasAttendance() {
        return this.summary && this.summary.lowestAttendance !== undefined && this.summary.lowestAttendance !== null;
    }
    get hasScholarship() {
        return this.summary && this.summary.scholarshipRate !== undefined && this.summary.scholarshipRate !== null;
    }
    get hasExams() {
        return this.summary && this.summary.exams && this.summary.exams.length > 0;
    }
    get hasCharges() {
        return this.summary && this.summary.charges && this.summary.charges.length > 0;
    }
    get feesTileClass() {
        return 'tile ' + (this.summary && this.summary.feesDue > 0 ? 'tile-warn' : 'tile-ok');
    }
    get attendanceTileClass() {
        return 'tile ' + (this.summary && this.summary.attendanceWarning ? 'tile-bad' : 'tile-ok');
    }
    get casesTileClass() {
        return 'tile ' + (this.summary && this.summary.openCases > 0 ? 'tile-warn' : '');
    }
    get attendanceNote() {
        return this.summary && this.summary.attendanceWarning ? 'Below 75%: hall ticket blocked' : 'Lowest course this semester';
    }
}