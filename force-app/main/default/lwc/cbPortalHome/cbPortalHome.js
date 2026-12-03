import { LightningElement } from 'lwc';
import whoAmI from '@salesforce/apex/CBPortalWho.whoAmI';
import respond from '@salesforce/apex/CBPortalWho.respond';

export default class CbPortalHome extends LightningElement {
    who;
    error;
    loaded = false;
    busy = false;
    notice;
    noticeIsError = false;

    connectedCallback() { this.load(); }

    load() {
        whoAmI()
            .then((d) => {
                this.who = {
                    ...d,
                    applications: (d.applications || []).map((a, i) => ({
                        key: 'a' + i,
                        intake: a.intake,
                        route: a.route,
                        status: a.status,
                        reason: a.reason,
                        merit: a.merit,
                        submittedAt: a.submittedAt,
                        badgeClass: this.badge(a.status)
                    })),
                    charges: (d.charges || []).map((c, i) => ({
                        key: 'c' + i,
                        category: c.category,
                        amount: c.amount,
                        dueDate: c.dueDate,
                        status: c.status
                    }))
                };
                this.error = undefined;
                this.loaded = true;
            })
            .catch((e) => {
                this.error = e.body && e.body.message ? e.body.message : 'We could not load your CampusBridge record.';
                this.loaded = true;
            });
    }

    badge(status) {
        const good = ['Offered', 'Enrolled', 'Eligible', 'Accepted'];
        const bad = ['Rejected', 'Closed', 'Declined', 'Expired'];
        if (good.includes(status)) return 'slds-badge slds-theme_success';
        if (bad.includes(status)) return 'slds-badge slds-theme_error';
        return 'slds-badge';
    }

    handleAccept() { this.send(true); }
    handleDecline() { this.send(false); }

    send(accept) {
        this.busy = true;
        this.notice = undefined;
        respond({ offerId: this.who.offerId, accept })
            .then((msg) => {
                this.notice = msg;
                this.noticeIsError = false;
                this.busy = false;
                this.load();
            })
            .catch((e) => {
                this.notice = e.body && e.body.message ? e.body.message : 'That could not be saved.';
                this.noticeIsError = true;
                this.busy = false;
            });
    }

    get isLoading() { return !this.loaded; }
    get isStudent() { return this.who && this.who.isStudent; }
    get isApplicant() { return this.who && this.who.isApplicant && this.who.signedIn; }
    get greeting() { return this.who && this.who.firstName ? 'Hello, ' + this.who.firstName : 'Welcome'; }
    get hasApplications() { return this.who && this.who.applications.length > 0; }
    get hasCharges() { return this.who && this.who.charges.length > 0; }
    get hasDue() { return this.who && this.who.amountDue > 0; }
    get showOffer() { return this.who && this.who.offerFound && this.who.offerId; }
    get noticeClass() {
        return this.noticeIsError
            ? 'slds-box slds-m-bottom_small slds-theme_error'
            : 'slds-box slds-m-bottom_small slds-theme_success';
    }
    get hasPrn() { return this.who && this.who.prn; }
    get hasSrn() { return this.who && this.who.srn; }
}
