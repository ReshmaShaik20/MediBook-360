@RestResource(urlMapping='/labresults/v1/*')
global without sharing class LabResultService {

    global class LabResultRequest {
        global String externalResultId;
        global String resultValue;
        global String resultNotes;
        global Datetime resultDateTime;
    }

    global class LabResultResponse {
        global Boolean success;
        global String message;
        global Id labOrderId;
    }

    @HttpPost
    global static LabResultResponse postResult() {
        RestResponse res = RestContext.response;
        LabResultRequest body;

        try {
            body = (LabResultRequest) JSON.deserialize(
                RestContext.request.requestBody.toString(),
                LabResultRequest.class
            );
        } catch (Exception e) {
            return fail(res, 400, 'Invalid JSON body.');
        }

        if (body == null || String.isBlank(body.externalResultId)) {
            return fail(res, 400, 'externalResultId is required.');
        }
        if (String.isBlank(body.resultValue)) {
            return fail(res, 400, 'resultValue is required.');
        }
        if (body.resultValue.length() > 255) {
            return fail(res, 400, 'resultValue must be 255 characters or fewer.');
        }

        List<Lab_Order__c> orders = [
            SELECT Id
            FROM Lab_Order__c
            WHERE External_Result_Id__c = :body.externalResultId
            LIMIT 1
        ];
        if (orders.isEmpty()) {
            return fail(res, 404, 'No lab order found for ' + body.externalResultId);
        }

        Lab_Order__c order = orders[0];
        order.Result_Value__c = body.resultValue;
        order.Result_Notes__c = body.resultNotes;
        order.Result_Date_Time__c = body.resultDateTime != null ? body.resultDateTime : System.now();
        order.Status__c = 'Result Received';

        try {
            update order;
        } catch (DmlException e) {
            return fail(res, 500, 'Could not save result: ' + e.getDmlMessage(0));
        }

        LabResultResponse ok = new LabResultResponse();
        ok.success = true;
        ok.message = 'Result saved.';
        ok.labOrderId = order.Id;
        res.statusCode = 200;
        return ok;
    }

    private static LabResultResponse fail(RestResponse res, Integer code, String msg) {
        res.statusCode = code;
        LabResultResponse r = new LabResultResponse();
        r.success = false;
        r.message = msg;
        return r;
    }
}