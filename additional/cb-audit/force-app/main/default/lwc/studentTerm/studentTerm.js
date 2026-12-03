import { LightningElement, wire } from 'lwc';
import getMine from '@salesforce/apex/StudentTermPortal.getMine';

export default class StudentTerm extends LightningElement {
    term;
    error;
    loaded = false;

    @wire(getMine)
    wiredTerm({ data, error }) {
        if (data) {
            this.term = {
                semester: data.semester,
                status: data.termStatus,
                amountDue: data.amountDue,
                courses: (data.courses || []).map((c, i) => ({
                    key: 'c' + i,
                    course: c.course,
                    credits: c.credits,
                    section: c.section,
                    teacher: c.teacher || 'Not assigned',
                    attendance: c.attendancePct === undefined || c.attendancePct === null ? 'No classes yet' : c.attendancePct + '% (' + c.present + '/' + c.held + ')',
                    attClass: c.lowAttendance ? 'slds-text-color_error' : '',
                    examAt: c.examAt,
                    hasExam: !!c.examAt,
                    examStatus: c.examStatus || 'Not booked'
                })),
                fees: (data.fees || []).map((f, i) => ({
                    key: 'f' + i, category: f.category, amount: f.amount, dueDate: f.dueDate, status: f.status,
                    statusClass: f.status === 'Paid' ? 'slds-text-color_success' : ''
                })),
                events: (data.events || []).map((e, i) => ({ key: 'e' + i, name: e.name, startsAt: e.startsAt, hasDate: !!e.startsAt, status: e.status }))
            };
            this.error = undefined;
            this.loaded = true;
        } else if (error) {
            this.error = error.body && error.body.message ? error.body.message : 'We could not load your semester.';
            this.loaded = true;
        }
    }

    get hasCourses() { return this.term && this.term.courses.length > 0; }
    get hasFees() { return this.term && this.term.fees.length > 0; }
    get hasEvents() { return this.term && this.term.events.length > 0; }
    get hasDue() { return this.term && this.term.amountDue > 0; }
    get coursesTitle() { return this.term && this.term.semester ? 'My courses, semester ' + this.term.semester : 'My courses'; }
}
