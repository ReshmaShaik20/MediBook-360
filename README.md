# MediBook 360

A Salesforce Platform app for **MediBook Hospitals**, a multi-speciality hospital group with one hospital in each of Karnataka, Maharashtra and West Bengal. It replaces phone-and-paper booking with one system for appointments, patient care and billing. All amounts are in Indian rupees (INR).

| | |
|---|---|
| **GitHub** | https://github.com/ReshmaShaik20/MediBook-360 |
| **Demo video** | _add link here_ |
| **Org type** | Salesforce Developer Edition |
| **API version** | 62.0 (Apex, LWC), project metadata 68.0 |

## Problems it solves

| Problem at MediBook | What the app does |
|---|---|
| Doctors get double-booked | A unique Slot Key (doctor + date/time) is filled by a before-save Flow, so the database itself rejects a second booking |
| Patients wait, no real-time availability | An LWC on the Doctor page shows free and booked slots for any date |
| No-shows are never followed up | A scheduled Flow marks missed appointments as No Show, frees the slot and creates a follow-up Task |
| Diagnoses sit in open spreadsheets | Consultation Notes are private, shared only with the state's Medical Director and the Medical Board |
| Lab results arrive on paper | A secured REST endpoint receives results from the lab system and updates the Lab Order |
| Invoices and waivers are uncontrolled | Roll-up invoices, plus a two-level waiver approval driven by a Custom Metadata threshold |
| No operational visibility | Five reports and two dashboards (weekly operations, COO executive) |

## Data model

Built with standard Account (one per hospital) and Contact (patients), plus custom objects:

| Object | Purpose | Key relationships |
|---|---|---|
| Department | A hospital department | Master-detail to Account (Hospital); lookup to User (Head of Department) |
| Doctor | A doctor's profile | Master-detail to Department; lookup to User |
| Doctor Schedule | Working hours for one date | Master-detail to Doctor |
| Appointment | A patient booking | Lookups to Contact (Patient) and Doctor |
| Consultation Note | Confidential clinical note | Lookup to Appointment (keeps its own owner and private sharing) |
| Lab Test | Catalog of tests | None |
| Lab Order | Junction between Appointment and Lab Test | Master-detail to both |
| Patient Invoice (`Invoice__c`) | The bill | Lookups to Appointment and Contact |
| Invoice Line Item | Billable items | Master-detail to Patient Invoice |
| Payment | Money received | Master-detail to Patient Invoice |

Notable fields and roll-ups:
- **Appointment:** `Slot_Key__c` (unique), `Has_Lab_Orders__c`, `Lab_Order_Count__c` (roll-up), `No_Show_Flag__c`.
- **Patient Invoice:** `Subtotal__c` and `Amount_Paid__c` (roll-up summaries), `Waiver_Amount__c`, `Net_Amount__c`, `Balance_Due__c`, `Needs_COO_Approval__c` (formulas).
- **Consultation Note:** `Hospital_State__c`, filled by a Flow so sharing rules can match on it.

## Security model

**Roles:** COO at the top, then a Medical Director per state, a Hospital Admin per state, then Doctor and Lab Technician under the Karnataka admin.

**Organization-wide defaults:** Appointment and Consultation Note are Private. Consultation Note does not grant access through the role hierarchy, so managers do not read notes by default.

| Persona | Test user | Access |
|---|---|---|
| Front Desk Executive, COO | System Administrator | Full setup access; COO approves waivers above the limit |
| Hospital Administrator | Test UserA | `Hospital Admin` and `Billing` permission sets; approves waivers up to the limit |
| Medical Director | Test UserA (role switched) | `Medical Director` permission set; reads notes for the state through a sharing rule |
| Billing Officer | Test UserA | `Billing` permission set |
| Doctor | Test UserB | `Doctor` permission set; sees own appointments through a Flow-created share |
| Lab Technician | Test UserC | `Lab Technician` permission set; Department = Lab |
| Lab system | Lab Integration user | `Lab_Integration` permission set; API-only access |

**Sharing:**
- Criteria-based rules share Consultation Notes by Hospital State with the matching Medical Director role, and with the **Medical Board** public group.
- A Flow creates an Appointment Share for the doctor's linked user.
- A criteria-based rule shares appointments that have lab orders with the Lab Technician role.
- A **restriction rule** limits users whose Department is `Lab` to appointments with lab orders.

## Automation and code

| Feature | Implementation |
|---|---|
| Double-booking prevention | Record-triggered Flow `Appointment Slot Key` builds `DoctorId|DateTime`; the field is Unique. Cancelled and No Show appointments clear the key so the slot can be rebooked |
| Real-time slots | Apex `SlotService.getSlots` and LWC `availableSlots` on the Doctor record page. Runs `without sharing` and returns only times, so no patient data is exposed |
| Hospital State on notes | Record-triggered Flow `Consultation Note Hospital State` |
| Doctor sees own appointments | Record-triggered Flow `Appointment Share With Doctor` |
| Lab flag | Flow `Lab Order Marks Appointment` ticks `Has_Lab_Orders__c` |
| No-show follow-up | Schedule-triggered Flow `No Show Follow Up` (daily; grace period 2 hours) |
| Lab results integration | Apex REST `LabResultService`, secured with an External Client App (client credentials flow) |
| Waiver approvals | Approval process `Waiver Approval V2`: Hospital Admin up to the limit, COO above it |
| Waiver threshold | Custom Metadata Type `Waiver_Setting__mdt` (record `Default`, `Hospital_Admin_Limit__c` = 20%) |

### Lab results API

`POST /services/apexrest/labresults/v1`

```json
{
  "externalResultId": "LAB-001",
  "resultValue": "Hemoglobin 13.5 g/dL",
  "resultNotes": "Within normal range",
  "resultDateTime": "2026-11-30T10:30:00Z"
}
```

| Status | Meaning |
|---|---|
| 200 | Result saved; Lab Order set to `Result Received` |
| 400 | Invalid JSON, missing `externalResultId` or `resultValue`, or value over 255 characters |
| 404 | No Lab Order with that External Result Id |
| 500 | Save failed |

Authentication uses the OAuth client credentials flow against an External Client App that runs as the Lab Integration user. **Consumer keys and secrets are not stored in this repository.**

## Reports and dashboards

Folder `MediBook Reports`: Appointments by Doctor and Status, No-Show Rate by Doctor, Revenue by Hospital, Waivers by Approver Level, Lab Orders by Status.

Folder `MediBook Dashboards`: **Weekly Operations Review** and **COO Executive Dashboard**.

## Tests

| Class | Covers |
|---|---|
| `SlotServiceTest` | Booked slots are unavailable, cancelled bookings free the slot, empty and missing inputs |
| `LabResultServiceTest` | Successful save, default result time, invalid JSON, missing fields, over-long value, unknown ID |

Latest run: **12 tests passing, 97% org-wide coverage** (`SlotService` 100%, `LabResultService` 95%).

```bash
sf apex run test --test-level RunLocalTests --code-coverage --result-format human --wait 20
```

## Setup

1. Create a Developer Edition org and enable **State and Country/Territory Picklists** (India, Bangladesh, Oman, Kenya; Karnataka, Maharashtra, West Bengal).
2. Create Test Users A, B and C, and set Test User C's Department to `Lab`.
3. Deploy the project:
   ```bash
   sf org login web --alias medibook --set-default
   sf project deploy start --source-dir force-app
   ```
4. Assign the permission sets: Billing and Hospital Admin to Test UserA, Doctor to Test UserB, Lab Technician to Test UserC.
5. Create the roles, the `Medical Board` public group, hospital Accounts with Billing State set, and the sharing and restriction rules (these are partly manual steps in a Developer Edition org).
6. Create the External Client App for the lab system, and a Lab Integration user with the `Lab_Integration` permission set.
7. Activate the Flows and the approval process.

## Known notes

- Approval processes cannot be edited after activation, so changes are made by cloning (`Waiver Approval V2`).
- The Medical Board group shares notes across all three states; remove a user from it to test role-only access.
- Scheduled Flows in Developer Edition orgs can start several minutes after their scheduled time.
