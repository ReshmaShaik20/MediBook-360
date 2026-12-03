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

    // ---- Bulk test: 200 appointments in one transaction ----
    @isTest
    static void bulkTwoHundredAppointmentsKeepSlotKeysUniqueAndSlotsBooked() {
        Doctor__c doc = [SELECT Id FROM Doctor__c LIMIT 1];
        Contact patient = [SELECT Id FROM Contact LIMIT 1];
        Date day = Date.today().addDays(2);

        // 08:00 to 11:20 with 1 minute slots gives exactly 200 slots
        insert new Doctor_Schedule__c(
            Doctor__c = doc.Id,
            Schedule_Date__c = day,
            Start_Time__c = Time.newInstance(8, 0, 0, 0),
            End_Time__c = Time.newInstance(11, 20, 0, 0),
            Slot_Duration_Minutes__c = 1,
            Status__c = 'Available'
        );

        Datetime first = Datetime.newInstance(day, Time.newInstance(8, 0, 0, 0));
        List<Appointment__c> appts = new List<Appointment__c>();
        for (Integer i = 0; i < 200; i++) {
            appts.add(new Appointment__c(
                Patient__c = patient.Id,
                Doctor__c = doc.Id,
                Appointment_Date_Time__c = first.addMinutes(i),
                Status__c = 'Booked'
            ));
        }

        Test.startTest();
        insert appts;   // flows (Slot Key, Share With Doctor) run in bulk
        List<SlotService.Slot> slots = SlotService.getSlots(doc.Id, day);
        Test.stopTest();

        Datetime dayStart = Datetime.newInstance(day, Time.newInstance(0, 0, 0, 0));
        Set<String> keys = new Set<String>();
        for (Appointment__c a : [
            SELECT Slot_Key__c FROM Appointment__c
            WHERE Doctor__c = :doc.Id
              AND Appointment_Date_Time__c >= :dayStart
              AND Appointment_Date_Time__c < :dayStart.addDays(1)
        ]) {
            keys.add(a.Slot_Key__c);
        }
        System.assertEquals(200, keys.size(), 'Every appointment gets its own Slot Key');
        System.assertEquals(200, slots.size(), 'One slot per minute from 08:00 to 11:20');

        Integer booked = 0;
        for (SlotService.Slot s : slots) {
            if (!s.available) { booked++; }
        }
        System.assertEquals(200, booked, 'All 200 slots are booked');
    }

    // ---- System.runAs test: Platform user with and without the Doctor permission set ----
    @isTest
    static void runAsPlatformUserWithAndWithoutDoctorPermissionSet() {
        Profile prof = [SELECT Id FROM Profile WHERE Name = 'Standard Platform User' LIMIT 1];
        List<PermissionSet> doctorPs = [SELECT Id FROM PermissionSet WHERE Label = 'Doctor' LIMIT 1];
        System.assertEquals(1, doctorPs.size(), 'The Doctor permission set must exist');

        User withPs = buildUser(prof.Id, 'withps');
        User withoutPs = buildUser(prof.Id, 'nops');

        // Setup objects (User, PermissionSetAssignment) must be inserted in a separate runAs block
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert new List<User>{ withPs, withoutPs };
            insert new PermissionSetAssignment(AssigneeId = withPs.Id, PermissionSetId = doctorPs[0].Id);
        }

        Doctor__c doc = [SELECT Id FROM Doctor__c LIMIT 1];
        Date tomorrow = Date.today().addDays(1);

        System.runAs(withPs) {
            System.assert(Schema.sObjectType.Consultation_Note__c.isAccessible(),
                'Doctor permission set can read Consultation Notes');
            System.assertEquals(2, SlotService.getSlots(doc.Id, tomorrow).size(),
                'Slot service works for a Platform user');
        }

        System.runAs(withoutPs) {
            System.assert(!Schema.sObjectType.Consultation_Note__c.isAccessible(),
                'Without the permission set the user cannot read Consultation Notes');
            System.assert(!Schema.sObjectType.Invoice__c.isCreateable(),
                'Without the permission set the user cannot create invoices');
        }
    }

    private static User buildUser(Id profileId, String tag) {
        String unique = tag + String.valueOf(Crypto.getRandomInteger()).replace('-', '');
        return new User(
            Alias = tag.left(8),
            Email = unique + '@medibook360.test',
            Username = unique + '@medibook360.test',
            LastName = 'Runas ' + tag,
            ProfileId = profileId,
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            TimeZoneSidKey = 'Asia/Kolkata'
        );
    }
}
