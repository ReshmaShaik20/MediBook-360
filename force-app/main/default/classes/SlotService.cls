public without sharing class SlotService {

    public class Slot {
        @AuraEnabled public String label;
        @AuraEnabled public Datetime startTime;
        @AuraEnabled public Boolean available;
    }

    @AuraEnabled
    public static List<Slot> getSlots(Id doctorId, Date slotDate) {
        List<Slot> result = new List<Slot>();
        if (doctorId == null || slotDate == null) {
            return result;
        }

        List<Doctor_Schedule__c> schedules = [
            SELECT Start_Time__c, End_Time__c, Slot_Duration_Minutes__c
            FROM Doctor_Schedule__c
            WHERE Doctor__c = :doctorId
              AND Schedule_Date__c = :slotDate
              AND Status__c = 'Available'
            ORDER BY Start_Time__c
        ];

        Datetime dayStart = Datetime.newInstance(slotDate, Time.newInstance(0, 0, 0, 0));
        Datetime dayEnd = dayStart.addDays(1);

        Set<Long> booked = new Set<Long>();
        for (Appointment__c a : [
            SELECT Appointment_Date_Time__c
            FROM Appointment__c
            WHERE Doctor__c = :doctorId
              AND Appointment_Date_Time__c >= :dayStart
              AND Appointment_Date_Time__c < :dayEnd
              AND Status__c NOT IN ('Cancelled', 'No Show')
        ]) {
            booked.add(a.Appointment_Date_Time__c.getTime());
        }

        for (Doctor_Schedule__c s : schedules) {
            Integer mins = (s.Slot_Duration_Minutes__c == null || s.Slot_Duration_Minutes__c <= 0)
                ? 15 : Integer.valueOf(s.Slot_Duration_Minutes__c);
            Datetime cursor = Datetime.newInstance(slotDate, s.Start_Time__c);
            Datetime endDt = Datetime.newInstance(slotDate, s.End_Time__c);

            while (cursor.addMinutes(mins) <= endDt) {
                Slot sl = new Slot();
                sl.startTime = cursor;
                sl.label = cursor.format('hh:mm a');
                sl.available = !booked.contains(cursor.getTime()) && cursor > System.now();
                result.add(sl);
                cursor = cursor.addMinutes(mins);
            }
        }
        return result;
    }
}