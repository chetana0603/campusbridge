import { LightningElement } from 'lwc';

import getMyProfile from '@salesforce/apex/ApplicantPortalController.getMyProfile';
import getOpenPools from '@salesforce/apex/ApplicantPortalController.getOpenPools';
import getMyApplications from '@salesforce/apex/ApplicantPortalController.getMyApplications';
import getApplicationForm from '@salesforce/apex/ApplicantPortalController.getApplicationForm';
import saveApplication from '@salesforce/apex/ApplicantPortalController.saveApplication';
import submitApplication from '@salesforce/apex/ApplicantPortalController.submitApplication';
import resubmitApplication from '@salesforce/apex/ApplicantPortalController.resubmitApplication';
import withdrawApplication from '@salesforce/apex/ApplicantPortalController.withdrawApplication';
import getMyEvidence from '@salesforce/apex/CBApplicantEvidenceService.getMyEvidence';
import linkEvidence from '@salesforce/apex/CBApplicantEvidenceService.linkEvidence';

export default class CbApplicantPortal extends LightningElement {
    profile = {};
    pools = [];
    applications = [];
    documents = [];
    form = {};

    view = 'home';
    step = 1;
    selectedId = null;
    loading = true;
    busy = false;
    error = '';
    message = '';

    acceptedFormats = ['.pdf', '.png', '.jpg', '.jpeg'];

    genderOptions = [
        { label: 'Female', value: 'Female' },
        { label: 'Male', value: 'Male' },
        { label: 'Other', value: 'Other' },
        { label: 'Prefer not to say', value: 'Prefer not to say' }
    ];

    categoryOptions = [
        { label: 'General', value: 'General' },
        { label: 'OBC', value: 'OBC' },
        { label: 'SC', value: 'SC' },
        { label: 'ST', value: 'ST' },
        { label: 'EWS', value: 'EWS' }
    ];

    async connectedCallback() {
        await this.refresh();
    }

    get applicantName() {
        return [this.profile.firstName, this.profile.lastName]
            .filter(Boolean).join(' ') || 'Applicant';
    }

    get hasApplications() {
        return this.applications.length > 0;
    }

    get hasPools() {
        return this.pools.length > 0;
    }

    get hasDocuments() {
        return this.documents.length > 0;
    }

    get isHome() {
        return this.view === 'home';
    }

    get isForm() {
        return this.view === 'form';
    }

    get isProgramStep() {
        return this.step === 1;
    }

    get isPersonalStep() {
        return this.step === 2;
    }

    get isAcademicStep() {
        return this.step === 3;
    }

    get isEvidenceStep() {
        return this.step === 4;
    }

    get isLastStep() {
        return this.step === 4;
    }

    get isFirstStep() {
        return this.step === 1;
    }

    get canGoBack() {
        return this.step > 1;
    }

    get canGoNext() {
        return this.step < 4;
    }

    get hasSavedApplication() {
        return !!this.selectedId;
    }

    get poolLocked() {
        return !!this.selectedId;
    }

    get currentApplication() {
        return this.applications.find(
            a => a.applicationId === this.selectedId
        );
    }

    get canEdit() {
        if (!this.selectedId) return true;
        return this.currentApplication?.canEdit === true;
    }

    get canSubmit() {
        return this.canEdit &&
            (!this.selectedId ||
             ['Draft', 'Submitted'].includes(this.form.status));
    }

    get canResubmit() {
        return this.canEdit &&
            this.form.status === 'Needs Correction';
    }

    get canWithdraw() {
        return this.selectedId &&
            ['Draft', 'Submitted', 'Needs Correction',
             'Eligible', 'Waitlisted'].includes(this.form.status);
    }

    get poolOptions() {
        return this.pools.map(p => ({
            label: `${p.programName} ? ${p.intakeName} (${p.routeCode})`,
            value: p.poolId
        }));
    }

    get stepLabel() {
        return ['Program', 'Personal Details',
            'Academic Details', 'Evidence & Review'][this.step - 1];
    }

    get showCorrection() {
        return this.form.status === 'Needs Correction';
    }

    get showOfferInfo() {
        return this.applications.some(a => !!a.offerId);
    }

    clearMessages() {
        this.error = '';
        this.message = '';
    }

    explainError(error) {
        return error?.body?.message ||
            error?.message ||
            'Something went wrong. Please try again.';
    }

    async refresh() {
        this.loading = true;
        this.clearMessages();

        try {
            const [profile, pools, applications] = await Promise.all([
                getMyProfile(),
                getOpenPools(),
                getMyApplications()
            ]);

            this.profile = profile || {};
            this.pools = pools || [];
            this.applications = applications || [];
        } catch (e) {
            this.error = this.explainError(e);
        } finally {
            this.loading = false;
        }
    }

    newApplication() {
        this.clearMessages();
        this.selectedId = null;
        this.documents = [];
        this.form = {
            ...this.profile,
            poolId: null,
            applicationId: null,
            status: 'Draft'
        };
        this.step = 1;
        this.view = 'form';
    }

    async openApplication(event) {
        this.clearMessages();
        this.busy = true;
        const applicationId = event.currentTarget.dataset.id;

        try {
            const [form, documents] = await Promise.all([
                getApplicationForm({ applicationId }),
                getMyEvidence({ applicationId })
            ]);

            this.selectedId = applicationId;
            this.form = form;
            this.documents = documents || [];
            this.step = 1;
            this.view = 'form';
        } catch (e) {
            this.error = this.explainError(e);
        } finally {
            this.busy = false;
        }
    }

    async goHome() {
        this.view = 'home';
        this.selectedId = null;
        this.documents = [];
        await this.refresh();
    }

    handleChange(event) {
        const field = event.currentTarget.dataset.field;
        let value = event.detail.value;

        if (field === 'passingYear') {
            value = value ? Number.parseInt(value, 10) : null;
        }
        if (field === 'merit') {
            value = value === '' || value === null
                ? null : Number(value);
        }

        this.form = { ...this.form, [field]: value };
    }

    nextStep() {
        if (this.canGoNext) {
            this.step += 1;
            this.clearMessages();
        }
    }

    previousStep() {
        if (this.canGoBack) {
            this.step -= 1;
            this.clearMessages();
        }
    }

    async save() {
        if (!this.canEdit || this.busy) return false;

        this.clearMessages();
        this.busy = true;

        try {
            const id = await saveApplication({
                form: {
                    ...this.form,
                    applicationId: this.selectedId
                }
            });

            this.selectedId = id;
            this.form = await getApplicationForm({ applicationId: id });
            this.applications = await getMyApplications();
            this.message = 'Application saved successfully.';
            return true;
        } catch (e) {
            this.error = this.explainError(e);
            return false;
        } finally {
            this.busy = false;
        }
    }

    async handleSave() {
        await this.save();
    }

    async handleSubmit() {
        if (!this.canSubmit || this.busy) return;

        const saved = await this.save();
        if (!saved) return;

        this.busy = true;
        try {
            this.message = await submitApplication({
                applicationId: this.selectedId
            });
            this.form = await getApplicationForm({
                applicationId: this.selectedId
            });
            this.applications = await getMyApplications();
        } catch (e) {
            this.error = this.explainError(e);
        } finally {
            this.busy = false;
        }
    }

    async handleResubmit() {
        if (!this.canResubmit || this.busy) return;

        const saved = await this.save();
        if (!saved) return;

        this.busy = true;
        try {
            this.message = await resubmitApplication({
                applicationId: this.selectedId
            });
            this.form = await getApplicationForm({
                applicationId: this.selectedId
            });
            this.applications = await getMyApplications();
        } catch (e) {
            this.error = this.explainError(e);
        } finally {
            this.busy = false;
        }
    }

    async handleWithdraw() {
        if (!this.canWithdraw || this.busy) return;

        const confirmed = window.confirm(
            'Withdraw this application? This action cannot be undone.'
        );
        if (!confirmed) return;

        this.busy = true;
        this.clearMessages();

        try {
            this.message = await withdrawApplication({
                applicationId: this.selectedId
            });
            this.form = await getApplicationForm({
                applicationId: this.selectedId
            });
            this.applications = await getMyApplications();
        } catch (e) {
            this.error = this.explainError(e);
        } finally {
            this.busy = false;
        }
    }

    async handleUploadFinished(event) {
        if (!this.selectedId || !this.canEdit) {
            this.error = 'Save an editable application before uploading.';
            return;
        }

        this.busy = true;
        this.clearMessages();

        try {
            for (const file of event.detail.files || []) {
                if (!file.documentId) {
                    throw new Error(
                        'File ID was not returned. Sign in to upload evidence.'
                    );
                }

                await linkEvidence({
                    applicationId: this.selectedId,
                    contentDocumentId: file.documentId
                });
            }

            this.documents = await getMyEvidence({
                applicationId: this.selectedId
            });
            this.message = 'Evidence linked to your application.';
        } catch (e) {
            this.error = this.explainError(e);
        } finally {
            this.busy = false;
        }
    }
}