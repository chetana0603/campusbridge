"""CampusBridge B6 interview-fast: Admissions Officer LWC using validated B3 Apex.
Run: python CampusBridge_B6_Interview_Fast.py
Creates a single new LWC; does not change Apex, permissions or org data.
"""
from pathlib import Path
import sys
import re
import xml.etree.ElementTree as ET

ROOT = Path(r"D:\cbdeploy\campusbridge-lwc")
if not ROOT.is_dir():
    ROOT = Path.cwd()
PROJECT = ROOT / 'sfdx-project.json'
if not PROJECT.exists():
    sys.exit(f"STOP: Salesforce project not found at {ROOT}. Run from project directory.")
BASE = ROOT / 'force-app' / 'main' / 'default'
REQUIRED = [
    BASE / 'classes' / 'CBAdmissionsReviewService.cls',
    BASE / 'classes' / 'CBAdmissionsReviewDTO.cls',
    BASE / 'permissionsets' / 'CB_Admissions.permissionset-meta.xml',
]
for path in REQUIRED:
    if not path.is_file():
        sys.exit(f'STOP: Existing B3 prerequisite missing: {path}')
service_text = REQUIRED[0].read_text(encoding='utf-8-sig')
for name in ('getReviewQueue', 'requestCorrection', 'verifyEvidence'):
    if name not in service_text:
        sys.exit(f'STOP: Expected B3 Apex method missing: {name}')

FOLDER = BASE / 'lwc' / 'cbAdmissionsWorkspace'
if FOLDER.exists():
    sys.exit(f'STOP: {FOLDER} already exists; no files overwritten.')

js = r'''import { LightningElement, wire } from 'lwc';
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
'''

html = r'''<template>
    <lightning-card title="CampusBridge | Admissions Review" icon-name="standard:approval">
        <div class="slds-p-around_medium">
            <p class="slds-text-body_regular slds-m-bottom_medium">
                Review submitted applications. Open each application record and its Related Files
                before requesting corrections or verifying evidence.
            </p>
            <lightning-button label="Refresh Queue" icon-name="utility:refresh"
                onclick={reload} disabled={isWorking}></lightning-button>

            <template if:true={loading}>
                <lightning-spinner alternative-text="Loading Admissions queue"></lightning-spinner>
            </template>
            <template if:true={error}>
                <div class="slds-notify slds-notify_alert slds-theme_error slds-m-top_medium"
                    role="alert"><span>{error}</span></div>
            </template>
            <template if:true={message}>
                <div class="slds-notify slds-notify_alert slds-theme_success slds-m-top_medium"
                    role="status"><span>{message}</span></div>
            </template>

            <template if:false={hasRecords}>
                <div class="slds-box slds-m-top_medium">No applications currently need review.</div>
            </template>

            <template for:each={records} for:item="item">
                <article key={item.applicationId} class="slds-box slds-m-top_medium">
                    <div class="slds-grid slds-wrap slds-grid_align-spread slds-gutters_small">
                        <div class="slds-col slds-size_1-of-1 slds-medium-size_2-of-3">
                            <h3 class="slds-text-heading_small">{item.applicantName}</h3>
                            <p>{item.applicationNumber} | {item.intakeName}</p>
                            <p>Status: <strong>{item.status}</strong></p>
                            <template if:true={item.hasSubmittedAt}>
                                <p>First submitted:
                                    <lightning-formatted-date-time value={item.submittedAt}
                                        year="numeric" month="short" day="2-digit"
                                        hour="2-digit" minute="2-digit"></lightning-formatted-date-time>
                                </p>
                            </template>
                            <template if:true={item.isCorrection}>
                                <p class="slds-m-top_x-small"><strong>Correction reason:</strong> {item.reason}</p>
                                <template if:true={item.hasDeadline}>
                                    <p>Due:
                                        <lightning-formatted-date-time value={item.correctionDeadline}
                                            year="numeric" month="short" day="2-digit"
                                            hour="2-digit" minute="2-digit"></lightning-formatted-date-time>
                                    </p>
                                </template>
                            </template>
                        </div>
                        <div class="slds-col slds-size_1-of-1 slds-medium-size_1-of-3">
                            <div class="slds-grid slds-wrap slds-grid_vertical-align-center slds-gutters_x-small">
                                <div class="slds-col slds-m-top_x-small">
                                    <lightning-button label="View Record &amp; Files" title="Open application record"
                                        data-id={item.applicationId} onclick={openRecord}
                                        disabled={isWorking}></lightning-button>
                                </div>
                                <template if:true={item.canReview}>
                                    <div class="slds-col slds-m-top_x-small">
                                        <lightning-button label="Request Correction"
                                            data-id={item.applicationId} data-name={item.applicantName}
                                            onclick={startCorrection} disabled={isWorking}></lightning-button>
                                    </div>
                                    <div class="slds-col slds-m-top_x-small">
                                        <lightning-button variant="brand" label="Verify Evidence &amp; Screen"
                                            data-id={item.applicationId} onclick={approveEvidence}
                                            disabled={isWorking}></lightning-button>
                                    </div>
                                </template>
                            </div>
                        </div>
                    </div>
                </article>
            </template>

            <template if:true={correctionOpen}>
                <section class="slds-box slds-m-top_large" aria-label="Request application correction">
                    <h3 class="slds-text-heading_small slds-m-bottom_small">
                        Request correction — {selectedName}
                    </h3>
                    <lightning-textarea label="Reason for correction"
                        value={correctionReason} onchange={updateReason}
                        maxlength="255" required></lightning-textarea>
                    <lightning-input type="datetime" label="Correction deadline"
                        value={correctionDeadline} onchange={updateDeadline}
                        required></lightning-input>
                    <div class="slds-m-top_medium">
                        <lightning-button variant="brand" label="Send Correction Request"
                            onclick={sendCorrection} disabled={isWorking}></lightning-button>
                        <lightning-button class="slds-m-left_small" label="Cancel"
                            onclick={cancelCorrection} disabled={isWorking}></lightning-button>
                    </div>
                </section>
            </template>
        </div>
    </lightning-card>
</template>
'''

metadata = '''<?xml version="1.0" encoding="UTF-8"?>
<LightningComponentBundle xmlns="http://soap.sforce.com/2006/04/metadata">
    <apiVersion>62.0</apiVersion>
    <isExposed>true</isExposed>
    <masterLabel>CampusBridge Admissions Workspace</masterLabel>
    <description>Admissions review queue, correction requests and evidence verification.</description>
    <targets>
        <target>lightning__AppPage</target>
        <target>lightning__HomePage</target>
    </targets>
</LightningComponentBundle>
'''

try:
    # XML parser needs quoted values; LWC templates use bare {expressions}.
    xml_check = re.sub(r"=\{([^}]+)\}", r'="{\1}"', html)
    xml_check = re.sub(r"\b(if|for):", r"\1-", xml_check)
    xml_check = re.sub(r"\srequired(?=>)", r' required="true"', xml_check)
    ET.fromstring(xml_check)
    ET.fromstring(metadata)
except ET.ParseError as exc:
    sys.exit(f'STOP: Invalid generated markup: {exc}')
FOLDER.mkdir(parents=True, exist_ok=False)
for filename, content in [
    ('cbAdmissionsWorkspace.js', js),
    ('cbAdmissionsWorkspace.html', html),
    ('cbAdmissionsWorkspace.js-meta.xml', metadata),
]:
    path = FOLDER / filename
    path.write_bytes(content.encode('utf-8'))  # no BOM
    print('CREATED:', path)
print('OK: B6 Admissions workspace source created. Org unchanged; run a dry-run first.')
