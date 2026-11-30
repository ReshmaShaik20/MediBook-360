@isTest
private class SlotServiceTest {

    @TestSetup
    static void setup() {
        Account acc = new Account(Name = 'Test Hospital');
        insert acc;

        Contact patient = new Contact(LastName = 'Patient', AccountId = acc.Id);
        insert patient;

        Department__c dept = new Department__c(
            Name = 'Cardiology',
            Department_Code__c = 'CARD-T',
            Hospital__c = acc.Id
        );
        insert dept;

        Doctor__c doc = new Doctor__c(
            Name = 'Dr Test',
            Department__c = dept.Id,
            Specialization__c = 'Cardiology',
            Registration_Number__c = 'T-1',
            Consultation_Fee__c = 500
        );
        insert doc;

        Date tomorrow = Date.today().addDays(1);
        insert new Doctor_Schedule__c(
            Doctor__c = doc.Id,
            Schedule_Date__c = tomorrow,
            Start_Time__c = Time.newInstance(9, 0, 0, 0),
            End_Time__c = Time.newInstance(10, 0, 0, 0),
            Slot_Duration_Minutes__c = 30,
            Status__c = 'Available'
        );

        insert new Appointment__c(
            Patient__c = patient.Id,
            Doctor__c = doc.Id,
            Appointment_Date_Time__c = Datetime.newInstance(tomorrow, Time.newInstance(9, 0, 0, 0)),
            Status__c = 'Booked'
        );
    }

    @isTest
    static void bookedSlotIsUnavailableAndFreeSlotIsAvailable() {
        Doctor__c doc = [SELECT Id FROM Doctor__c LIMIT 1];
        Date tomorrow = Date.today().addDays(1);

        Test.startTest();
        List<SlotService.Slot> slots = SlotService.getSlots(doc.Id, tomorrow);
        Test.stopTest();

        System.assertEquals(2, slots.size(), 'Two 30 minute slots expected');
        System.assertEquals(false, slots[0].available, 'First slot is booked');
        System.assertEquals(true, slots[1].available, 'Second slot is free');
    }

    @isTest
    static void cancelledAppointmentFreesTheSlot() {
        Doctor__c doc = [SELECT Id FROM Doctor__c LIMIT 1];
        Appointment__c appt = [SELECT Id FROM Appointment__c LIMIT 1];
        appt.Status__c = 'Cancelled';
        update appt;

        List<SlotService.Slot> slots = SlotService.getSlots(doc.Id, Date.today().addDays(1));

        System.assertEquals(true, slots[0].available, 'Cancelled booking frees the slot');
    }

    @isTest
    static void emptyResultsForMissingInputsOrNoSchedule() {
        Doctor__c doc = [SELECT Id FROM Doctor__c LIMIT 1];

        System.assertEquals(0, SlotService.getSlots(null, Date.today()).size());
        System.assertEquals(0, SlotService.getSlots(doc.Id, null).size());
        System.assertEquals(0, SlotService.getSlots(doc.Id, Date.today().addDays(30)).size());
    }
}