import { LightningElement, wire } from 'lwc';
import getMine from '@salesforce/apex/StudentCoursesPortal.getMine';

export default class StudentCoursesResults extends LightningElement {
    rows;
    error;
    loaded = false;

    @wire(getMine)
    wiredRows({ data, error }) {
        if (data) {
            this.rows = data.map((r, i) => ({
                key: 'r' + i,
                semester: r.semester,
                course: r.course,
                credits: r.credits,
                status: r.status,
                published: r.published,
                grade: r.published ? r.grade : '',
                points: r.published && r.points !== undefined && r.points !== null ? r.points : '',
                outcome: r.published ? r.outcome : 'Pending',
                outcomeClass: r.published ? (r.outcome === 'Pass' ? 'slds-text-color_success' : 'slds-text-color_error') : 'slds-text-color_weak'
            }));
            this.error = undefined;
            this.loaded = true;
        } else if (error) {
            this.error = error.body && error.body.message ? error.body.message : 'We could not load your courses.';
            this.rows = undefined;
            this.loaded = true;
        }
    }

    get hasRows() { return this.rows && this.rows.length > 0; }
    get showEmpty() { return this.loaded && !this.error && !this.hasRows; }
}