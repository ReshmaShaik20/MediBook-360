import { LightningElement, api } from 'lwc';
import getSlots from '@salesforce/apex/SlotService.getSlots';

export default class AvailableSlots extends LightningElement {
    @api recordId;
    selectedDate;
    slots = [];
    error;
    loading = false;

    connectedCallback() {
        const now = new Date();
        this.selectedDate = new Date(now.getTime() - now.getTimezoneOffset() * 60000)
            .toISOString()
            .slice(0, 10);
        this.loadSlots();
    }

    handleDateChange(event) {
        this.selectedDate = event.target.value;
        this.loadSlots();
    }

    handleRefresh() {
        this.loadSlots();
    }

    async loadSlots() {
        if (!this.recordId || !this.selectedDate) {
            return;
        }
        this.loading = true;
        this.error = undefined;
        try {
            const data = await getSlots({
                doctorId: this.recordId,
                slotDate: this.selectedDate
            });
            this.slots = data.map((s, index) => ({
                ...s,
                key: `${index}-${s.label}`,
                disabled: !s.available,
                variant: s.available ? 'brand' : 'neutral'
            }));
        } catch (e) {
            this.slots = [];
            this.error =
                e && e.body && e.body.message ? e.body.message : 'Could not load slots.';
        } finally {
            this.loading = false;
        }
    }

    get hasSlots() {
        return this.slots.length > 0;
    }
}