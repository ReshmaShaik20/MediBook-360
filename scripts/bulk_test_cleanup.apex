// Run AFTER you have taken the screenshots: removes the 200 test appointments.
DateTime startDt = DateTime.newInstance(2027, 3, 1, 8, 0, 0);
DateTime endDt   = startDt.addMinutes(15 * 200);
List<Appointment__c> toDelete = [SELECT Id FROM Appointment__c
                                 WHERE Appointment_Date_Time__c >= :startDt
                                   AND Appointment_Date_Time__c < :endDt];
System.debug('Deleting ' + toDelete.size() + ' test appointments');
delete toDelete;
