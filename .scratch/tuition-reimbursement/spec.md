# Spec: Tuition Reimbursement tracking in Oracle APEX

Status: `ready-for-agent` (stored locally until the GitHub CLI is set up)

Terms follow `GLOSSARY.md`: **Claim**, **Eligible Employee**, **Eligible Course**, **Eligible Expense**, **Passing Grade**, **Academic Term**, **Academic Year**, **Term Limit**, **Annual Limit**, **Payment Confirmation**.

## Problem Statement

Mesa Plains Industries (6,000 employees) pays back eligible employees for college courses. Today an SAP application tracks each Claim from submission to Payment Confirmation, and the company wants to move that tracking to Oracle APEX.

Employees can't easily see three things:
- what they're allowed to claim,
- who is reviewing their Claim right now,
- whether they've been paid.

Benefits approves Claims and Payroll pays them, in separate systems. Benefits and Payroll then have trouble reconciling what was approved against what was paid.

## Solution

An Oracle APEX application becomes the system of record for Claims, from submission through approval. SAP Payroll stays the system of record for money: it pays approved amounts and sends back a Payment Confirmation for each one.

What each group gets:
- **Employees** see their remaining Term Limit and Annual Limit. They submit a Claim with a grade report and an itemized receipt, then follow its status: who has it now and whether it's been paid.
- **Reviewers** approve, partially approve, deny, or return a Claim for more information.
- **Benefits and Payroll** share a reconciliation view that compares the approved amount, the amount sent to Payroll, and the amount actually paid for every Claim.

## User Stories

### Employee: knowing what they can claim
1. As an employee, I want to see whether I am currently an Eligible Employee, so that I know whether I can take part before I enroll.
2. As an employee, I want to see why I'm not eligible (not full-time, fewer than 90 days of service, not active), so that I know when I will be.
3. As an employee, I want to see the date my 90 days of service is reached, so that I can pick a term that starts after it.
4. As an employee, I want to see how much of my Term Limit is left for each Academic Term, so that I know how much I can still claim.
5. As an employee, I want to see how much of my Annual Limit is left for each Academic Year, so that I can plan the rest of my courses.
6. As an employee, I want to read the program rules (Eligible Courses, Eligible Expenses, Passing Grade, deadlines) inside the app, so that I don't need to look anywhere else.
7. As an employee, I want to see what I've been paid this calendar year, so that I know when I'm near the $5,250 tax-free amount.

### Employee: submitting a Claim
8. As an employee, I want to start a Claim for one Academic Term at one school, so that I'm paid back after a semester.
9. As an employee, I want to start one Claim covering a whole Academic Year at one school, so that I can file once a year.
10. As an employee, I want to enter my school's term and year dates, so that the limits match my school's calendar.
11. As an employee, I want to list each course with its level (undergraduate or graduate), credit hours, final grade and pass/fail flag, so that each course is reviewed on its own.
12. As an employee, I want to explain how each course relates to my job or degree program, so that the reviewer can confirm it's an Eligible Course.
13. As an employee, I want to list tuition and each required fee separately, so that every Eligible Expense is counted.
14. As an employee, I want to enter any scholarships, grants or other employer aid, so that the amount paid back is correct.
15. As an employee, I want to upload my official grade report and itemized receipt, so that my Claim has the required evidence.
16. As an employee, I want to be stopped from submitting without a grade report and receipt, so that my Claim isn't sent back for something obvious.
17. As an employee, I want to be warned before submitting if a course lacks a Passing Grade, so that I don't claim something that will be denied.
18. As an employee, I want to be told when my Claim is more than my remaining limits, so that I know only part of it can be approved.
19. As an employee, I want to be stopped from submitting after the 90-day filing deadline, with the deadline shown, so that I understand why.
20. As an employee, I want to save a draft and finish it later, so that I can collect documents first.
21. As an employee, I want to withdraw a Claim before it's decided, so that I can fix mistakes.
22. As an employee, I want to answer a request for more information and resubmit the same Claim, so that I don't lose my place.

### Employee: tracking
23. As an employee, I want to see the status of each Claim, so that I know where it stands.
24. As an employee, I want to see the name and role of whoever has my Claim now, so that I know who's reviewing it.
25. As an employee, I want a dated history of every status change, so that I can see how long each step took.
26. As an employee, I want to see the approved amount for each course and the reason for any course that was denied or reduced, so that I understand the decision.
27. As an employee, I want to see when my Claim was sent to Payroll and the pay date from the Payment Confirmation, so that I know when the money arrives.
28. As an employee, I want an email when my Claim is returned, decided or paid, so that I don't have to keep checking.
29. As an employee, I want to see only my own Claims, so that my records stay private.

### Reviewers
30. As a manager, I want a queue of Claims from my direct reports that need a job-relatedness review, so that I can confirm each course is an Eligible Course.
31. As a manager, I want to mark each course as job-related or not, with a comment, so that Benefits has my input.
32. As a Benefits Specialist, I want a queue of Claims waiting for my decision, oldest first, so that I can process them fairly.
33. As a Benefits Specialist, I want the eligibility, limit and deadline checks already done for me, so that I don't have to work them out by hand.
34. As a Benefits Specialist, I want to see whether the employee was eligible on each term's start date and active on the submission date, so that I can approve with confidence.
35. As a Benefits Specialist, I want to view the uploaded documents next to the Claim, so that I can check grades and amounts.
36. As a Benefits Specialist, I want to approve, reduce or deny each course with a required reason code, so that decisions are consistent and can be explained.
37. As a Benefits Specialist, I want the approved total capped at the remaining Term Limit and Annual Limit automatically, so that a Claim can't go over a limit.
38. As a Benefits Specialist, I want to return a Claim to the employee with a note, so that missing information gets fixed.
39. As a Benefits Specialist, I want to confirm the school is accredited, so that only Eligible Courses are paid.
40. As a Benefits Specialist, I want to reverse a decision before it's sent to Payroll, so that I can fix my own mistakes.

### Payroll
41. As a Payroll analyst, I want approved Claims sent to Payroll in batches, each with a claim reference, employee ID and approved amount, so that I can pay them in the next pay cycle.
42. As a Payroll analyst, I want Payment Confirmations (claim reference, amount paid, pay date, payroll document number) loaded back into APEX, so that the Claim shows as paid.
43. As a Payroll analyst, I want a Payment Confirmation that doesn't match a Claim, or doesn't match its amount, to be rejected and listed for me, so that bad data doesn't mark a Claim paid.
44. As a Payroll analyst, I want Claims for employees who left after submitting to be flagged, so that I pay them on the final paycheck or off-cycle.

### Reconciliation
45. As a Benefits manager, I want a reconciliation report that shows the approved, sent and paid amounts for each Claim, with any differences, so that Benefits and Payroll agree.
46. As a Benefits manager, I want to filter the report by pay period, date range and status, so that I can reconcile one payroll cycle at a time.
47. As a Benefits manager, I want a list of Claims that were approved but not paid after a set number of days, so that stuck payments are followed up.
48. As a Payroll analyst, I want totals per employee per calendar year, so that I can check the taxable amount over $5,250.
49. As a Benefits manager, I want to export the reconciliation report, so that I can share it with Finance.

### Administration and audit
50. As an administrator, I want to change the limit amounts, the minimum grade, the filing deadline and the service requirement without changing code, so that a policy change doesn't need a new release.
51. As an administrator, I want to assign roles (Employee, Manager, Benefits Specialist, Payroll Analyst, Benefits Manager, Administrator), so that people only do what their role allows.
52. As an auditor, I want every change to a Claim recorded with who made it and when, so that decisions can be traced.
53. As an administrator, I want employee status, full-time flag, hire date and manager kept in sync from SAP HR, so that eligibility checks use current data.

## Implementation Decisions

### System split
- APEX is the system of record for each Claim, from draft through decision and the handoff to Payroll.
- SAP Payroll is the system of record for money. APEX never issues a payment.
- APEX gets employee master data from SAP HR: status, full-time flag, hire or service date, and manager. Eligibility is always checked against this data.

### The Claims package is the only place business rules live
- All rules live in one PL/SQL package, the **Claims API**. APEX pages only call it, and they hold no business logic.
- Its operations:
  - get eligibility for an employee on a date,
  - get remaining limits for an employee,
  - create or update a draft,
  - submit, withdraw, return or resubmit a Claim,
  - record a manager's job-relatedness review,
  - record a Benefits decision for each course,
  - queue approved Claims for Payroll,
  - load Payment Confirmations,
  - produce the reconciliation results.
- Each operation either succeeds completely or makes no change, and it reports a specific error when a rule is broken.

### Data model (main entities)
- **Employee snapshot** (from SAP HR).
- **School**: name, accreditation.
- **Claim**: employee, school, scope (one Academic Term or one Academic Year), status, submitted date, total requested, total approved.
- **Claim Term**: one row for each Academic Term the Claim covers, with the school's start and end dates, and the Academic Year it belongs to by the school's calendar.
- **Claim Course**: term, course title and number, level, credit hours, final grade, pass/fail flag, job-relatedness explanation, manager result, Benefits decision and reason code, approved amount.
- **Claim Expense**: course or term, type (tuition or required fee), amount, aid applied.
- **Attachment**: grade report or receipt.
- **Status History**: every change, with the user and time.
- **Payroll Batch**: the approved amounts sent to Payroll.
- **Payment Confirmation**.
- **Policy Settings**: the limits, minimum grade, deadline and service days as editable values.

### Claim statuses
`Draft → Submitted → Manager Review → Benefits Review → (Returned ↺ Submitted) → Approved | Partially Approved | Denied → Sent to Payroll → Paid`. A Claim can be `Withdrawn` at any point before a decision.

The Claim always shows who currently has it.

### Rules (all enforced in the Claims API)
- **Employee eligibility:**
  - active, full-time and at least 90 days of service on **each covered term's start date**, checked separately for each term;
  - active on the submission date.
- **Course eligibility:**
  - the school is accredited;
  - the course is job-related or part of a job-related degree program, confirmed by the employee's manager;
  - the final grade is a Passing Grade (C or better, or Pass).
- **Eligible Expenses:** tuition plus every fee the school requires.
- **Term Limit:** $4,000 per Academic Term.
- **Annual Limit:** $8,000 per Academic Year, using each school's own calendar.
- **What counts against the limits:** both approved and paid amounts. A Denied or Withdrawn Claim doesn't count.
- **Claims covering a whole year:** each term inside a yearly Claim gets its own Term Limit.
- **One Claim per term:** an Academic Term can't appear in more than one open or paid Claim for the same employee.
- **Filing deadline:** the Claim is submitted within 90 days after the term ends, with both a grade report and an itemized receipt attached.
- **Leaving after submitting:** if the employee leaves after submitting, the Claim is still reviewed and paid. It is flagged so Payroll pays it on the final paycheck or off-cycle.

### Payroll interface
- The interface uses staging tables:
  - **Outbound:** approved amounts, with a claim reference, employee ID, amount and batch ID.
  - **Inbound:** Payment Confirmations, with a claim reference, amount paid, pay date and payroll document number.
- Loading confirmations is safe to repeat: the same confirmation loaded twice changes nothing.
- A confirmation is rejected if its claim reference is unknown, its amount doesn't match, or it is a duplicate. Rejected confirmations go to an exception list.
- SAP Payroll decides how much of a payment is taxable above the $5,250 Section 127 limit. APEX sends only the approved amount.

### Security
- APEX authorization schemes are based on role.
- Employees can only see their own Claims, enforced in the data layer and not only on the page.
- Managers can only see Claims from their direct reports.

### Notifications
- The employee gets an email when a Claim is returned, decided or paid.
- Reviewers get an email when a Claim enters their queue.

## Testing Decisions

- **Seam:** there is one seam, the Claims API package. Tests call its operations and check what comes back: statuses, amounts, remaining limits, errors and reconciliation rows. They never check internal tables or private procedures.
- **SAP is mocked at the staging tables.** Tests insert employee snapshot rows and inbound Payment Confirmation rows, then call the API. Outbound tests read the outbound staging rows.
- **Framework:** utPLSQL. Each test sets up its own data and runs in a transaction that is rolled back.
- **What to cover:**
  - **Eligibility:** right at 90 days and one day short; part-time on the term start date; switching from full-time to part-time partway through a yearly Claim; leaving before submitting (blocked); leaving after submitting (paid and flagged).
  - **Limits:**
    - exactly $4,000 and $4,000.01 in one term;
    - a yearly Claim whose terms add up to more than $8,000;
    - a second Claim in the same Academic Year;
    - a denied or withdrawn Claim giving its limit back;
    - an employee at two schools with different calendars.
  - **Course rules:** C vs. C−; Pass vs. Fail; Incomplete or withdrawn courses; unaccredited school; manager marks the course not job-related.
  - **Expenses:** required fees included; aid subtracted; aid larger than the expense gives $0, not a negative amount.
  - **Deadline:** submitting on day 90 and on day 91; a missing grade report or receipt blocks submission.
  - **Duplicates:** the same term on two Claims is rejected.
  - **Status changes:** every allowed change, and every forbidden change rejected (for example, Paid → Withdrawn).
  - **Payment Confirmations:** one that matches; an amount that doesn't match; an unknown claim reference; the same confirmation loaded twice.
  - **Reconciliation:** approved vs. sent vs. paid differences; Claims approved but never paid.
  - **Policy settings:** changing a limit in settings changes the result without changing code.
- **APEX smoke checks:** a few manual or scripted checks that each role only reaches its own pages, and that an employee can't open another employee's Claim by changing the URL.
- **Prior art:** the repo has no code or tests yet. These will be the first.

## Out of Scope

- Making payments, or working out taxes or withholding. Both stay in SAP Payroll.
- A pre-approval step.
- Repayment agreements and recovering money from employees who leave.
- Changes to SAP HR or SAP Payroll other than the staging interface.
- Books, supplies, parking and other costs that aren't required fees.
- A mobile app (APEX's responsive pages are enough).

## Further Notes

These came up while writing the spec and are **not yet confirmed**. Each one is treated as an assumption above until you decide it:

1. **Who reviews job-relatedness?** Your choice of rule (b) implies a manager review. The spec assumes the employee's manager reviews first and a Benefits Specialist decides last.
2. **Deadline for a yearly Claim.** With a 90-day deadline per term, a yearly Claim filed in summer would miss the fall term's deadline. Is the deadline counted from the end of each term, or from the end of the last term in the Claim?
3. **Scholarships and aid.** You confirmed "all required fees" but not whether aid is subtracted. The spec subtracts it.
4. **Incomplete grades.** Is an Incomplete denied, or held until the final grade is posted? The spec treats it as not eligible until a Passing Grade is posted.
5. **"Semesters" and quarter-system schools.** An Academic Term is a semester. How should schools on quarters or 8-week terms be handled?
6. **Two schools in one year.** With each school's own calendar, can an employee at two schools receive $8,000 from each in overlapping years? The spec assumes the Annual Limit applies separately to each school's year.
7. **Claims already in SAP at cutover.** The spec doesn't yet cover moving Claims that are still in progress in SAP, or history, into APEX.
8. **Appeals.** There is no appeal process for a denied course yet.
