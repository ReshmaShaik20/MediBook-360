// MediBook 360 - 200-record bulk test (run in Developer Console > Execute Anonymous Apex)
Contact patient = [SELECT Id FROM Contact LIMIT 1];
Doctor__c doc = [SELECT Id FROM Doctor__c WHERE Name = 'Dr. Ravi Kumar' LIMIT 1];
DateTime startDt = DateTime.newInstance(2027, 3, 1, 8, 0, 0);
DateTime endDt   = startDt.addMinutes(15 * 200);

List<Appointment__c> appts = new List<Appointment__c>();
for (Integer i = 0; i < 200; i++) {
    appts.add(new Appointment__c(
        Patient__c = patient.Id,                       // change if your lookup API name differs
        Doctor__c = doc.Id,
        Appointment_Date_Time__c = startDt.addMinutes(15 * i),
        status__c = 'Booked'
    ));
}
Database.SaveResult[] results = Database.insert(appts, true);   // one transaction, flows run in bulk

Integer ok = 0;
for (Database.SaveResult r : results) { if (r.isSuccess()) ok++; }

Set<String> keys = new Set<String>();
for (Appointment__c a : [SELECT Slot_Key__c FROM Appointment__c
                         WHERE Appointment_Date_Time__c >= :startDt
                           AND Appointment_Date_Time__c < :endDt]) {
    keys.add(a.Slot_Key__c);
}
Integer shares = [SELECT COUNT() FROM Appointment__Share
                  WHERE Parent.Appointment_Date_Time__c >= :startDt
                    AND Parent.Appointment_Date_Time__c < :endDt
                    AND RowCause = 'Manual'];

System.debug('BULK TEST: inserted OK = ' + ok + ' of 200');
System.debug('BULK TEST: distinct Slot Keys = ' + keys.size() + ' (expected 200)');
System.debug('BULK TEST: Appointment shares created for the doctor user = ' + shares);
System.debug('BULK TEST: SOQL queries used = ' + Limits.getQueries() + ' of ' + Limits.getLimitQueries());
System.debug('BULK TEST: DML statements used = ' + Limits.getDmlStatements() + ' of ' + Limits.getLimitDmlStatements());
System.debug('BULK TEST: DML rows used = ' + Limits.getDmlRows() + ' of ' + Limits.getLimitDmlRows());
System.debug('BULK TEST: CPU time (ms) = ' + Limits.getCpuTime() + ' of ' + Limits.getLimitCpuTime());
