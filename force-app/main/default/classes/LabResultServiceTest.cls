@isTest
private class LabResultServiceTest {

    @TestSetup
    static void setup() {
        Account acc = new Account(Name = 'Test Hospital');
        insert acc;

        Contact patient = new Contact(LastName = 'Patient', AccountId = acc.Id);
        insert patient;

        Department__c dept = new Department__c(
            Name = 'Cardiology',
            Department_Code__c = 'CARD-L',
            Hospital__c = acc.Id
        );
        insert dept;

        Doctor__c doc = new Doctor__c(
            Name = 'Dr Lab Test',
            Department__c = dept.Id,
            Specialization__c = 'Cardiology',
            Registration_Number__c = 'L-1',
            Consultation_Fee__c = 500
        );
        insert doc;

        Appointment__c appt = new Appointment__c(
            Patient__c = patient.Id,
            Doctor__c = doc.Id,
            Appointment_Date_Time__c = System.now().addDays(2),
            Status__c = 'Booked'
        );
        insert appt;

        Lab_Test__c test = new Lab_Test__c(
            Name = 'Complete Blood Count',
            Test_Code__c = 'CBC-T',
            Price__c = 350
        );
        insert test;

        insert new Lab_Order__c(
            Appointment__c = appt.Id,
            Lab_Test__c = test.Id,
            Status__c = 'Ordered',
            External_Result_Id__c = 'LAB-T-001'
        );
    }

    private static LabResultService.LabResultResponse send(String jsonBody) {
        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/labresults/v1';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(jsonBody);
        RestContext.request = req;
        RestContext.response = new RestResponse();
        return LabResultService.postResult();
    }

    private static String body(String externalId, String value) {
        LabResultService.LabResultRequest r = new LabResultService.LabResultRequest();
        r.externalResultId = externalId;
        r.resultValue = value;
        r.resultNotes = 'Within normal range';
        r.resultDateTime = Datetime.newInstance(2026, 11, 30, 10, 30, 0);
        return JSON.serialize(r);
    }

    @isTest
    static void savesResultAndMarksOrderReceived() {
        Test.startTest();
        LabResultService.LabResultResponse res = send(body('LAB-T-001', 'Hb 13.5 g/dL'));
        Test.stopTest();

        System.assertEquals(200, RestContext.response.statusCode);
        System.assertEquals(true, res.success);

        Lab_Order__c o = [
            SELECT Status__c, Result_Value__c, Result_Notes__c, Result_Date_Time__c
            FROM Lab_Order__c WHERE External_Result_Id__c = 'LAB-T-001'
        ];
        System.assertEquals('Result Received', o.Status__c);
        System.assertEquals('Hb 13.5 g/dL', o.Result_Value__c);
        System.assertEquals('Within normal range', o.Result_Notes__c);
        System.assertNotEquals(null, o.Result_Date_Time__c);
    }

    @isTest
    static void defaultsResultTimeWhenNotSent() {
        LabResultService.LabResultRequest r = new LabResultService.LabResultRequest();
        r.externalResultId = 'LAB-T-001';
        r.resultValue = 'Normal';

        LabResultService.LabResultResponse res = send(JSON.serialize(r));

        System.assertEquals(200, RestContext.response.statusCode);
        Lab_Order__c o = [SELECT Result_Date_Time__c FROM Lab_Order__c WHERE External_Result_Id__c = 'LAB-T-001'];
        System.assertNotEquals(null, o.Result_Date_Time__c);
    }

    @isTest
    static void rejectsInvalidJson() {
        LabResultService.LabResultResponse res = send('this is not json');

        System.assertEquals(400, RestContext.response.statusCode);
        System.assertEquals(false, res.success);
    }

    @isTest
    static void rejectsMissingExternalId() {
        LabResultService.LabResultResponse res = send(body(null, 'Normal'));

        System.assertEquals(400, RestContext.response.statusCode);
        System.assertEquals(false, res.success);
    }

    @isTest
    static void rejectsMissingResultValue() {
        LabResultService.LabResultResponse res = send(body('LAB-T-001', ''));

        System.assertEquals(400, RestContext.response.statusCode);
        System.assertEquals(false, res.success);
    }

    @isTest
    static void rejectsResultValueThatIsTooLong() {
        LabResultService.LabResultResponse res = send(body('LAB-T-001', 'x'.repeat(256)));

        System.assertEquals(400, RestContext.response.statusCode);
        System.assertEquals(false, res.success);
    }

    @isTest
    static void returnsNotFoundForUnknownId() {
        LabResultService.LabResultResponse res = send(body('DOES-NOT-EXIST', 'Normal'));

        System.assertEquals(404, RestContext.response.statusCode);
        System.assertEquals(false, res.success);

        Lab_Order__c o = [SELECT Status__c FROM Lab_Order__c WHERE External_Result_Id__c = 'LAB-T-001'];
        System.assertEquals('Ordered', o.Status__c, 'Existing order must stay untouched');
    }
}