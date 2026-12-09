# final-project-CIDM-4390

Mission statement:

Mesa Plains Industries, a fictional employer with 6,000 employees, offers tuition reimbursement to eligible employees who take college courses. Its SAP application tracks claims from submission through payment confirmation. The company wants to move that tracking function to Oracle APEX. Employees need to know what they can claim, who is reviewing their request, and whether reimbursement has been paid. Benefits and Payroll need to reconcile decisions and payments.

PBI #1: Feature: Submit a claim after the term

User Story
As an employee, I want to submit a tuition reimbursement claim after my term ends so that I can be reimbursed for courses I completed.

Acceptance Criteria
The employee can start a claim for a specific term and enter one or more courses, each with the cost paid.
The employee can attach supporting documents (such as a school receipt and grade report), and a single document can cover more than one course.
The employee can save the claim as a draft and return later to finish it.
If a required document such as the receipt is missing, the claim cannot be submitted and stays a draft until the document is added.
When a completed claim is submitted, it goes to the employee's direct manager for review, and the employee can see who needs to act next.

PBI #2: Feature: Review the educational purpose

User Story
As a manager, I want to review the courses in my employee's claim and how they connect to their work so that only job-relevant education moves forward for reimbursement.

Acceptance Criteria
The manager can view each course in the claim and its stated connection to the employee's work or development plan.
When the manager endorses the claim, it goes to HR Benefits.
The manager can return the claim to the employee with a question when the purpose is unclear.
When the employee submits a correction, the claim goes back to the same manager who returned it.
If the manager declines the claim, the employee can see the reason for the decline and the claim closes.

PBI #3: Feature: Verify evidence and determine reimbursement

User Story
As an HR Benefits reviewer, I want to verify a claim's evidence and determine the reimbursable amount so that employees are paid accurately and within policy limits.

Acceptance Criteria
The reviewer can verify employee eligibility, proof of payment, and passing grades for each course.
The reviewer can set the eligible cost for each course, and the system flags duplicate expenses.
Term and annual limits are applied, and the reviewer records the claim decision and the approved amount.
If any amount is reduced or denied, the employee can see the reason.
If a receipt is unreadable or can't be matched to a course, the reviewer can return the claim and say what is missing. After correction, the claim goes back to HR, unless the employee changed a course or its stated purpose; in that case, the manager reviews the revised claim before HR continues.

PBI #4: Feature: Confirm payment and check claim history

As a payroll specialist, I want to record payment for approved claims so that employees can see when and how they were reimbursed.

Acceptance Criteria
Payroll can see a list of approved claims awaiting payment.
After payment is confirmed through the separate payroll process, Payroll can record the payment amount, date, and reference.
If a payment fails, the claim stays approved and awaiting payment, and the issue is recorded for follow-up.
While payment is pending, the employee can see that the claim was approved.
Once payment is confirmed, the employee can see the payment amount, date, and reference.

PBI #5: Feature: Role-Based Access to Claims

User Story
As an organization, I want each role to see only the claims and information it needs so that employee data stays private and each person can do their part of the process.

Acceptance Criteria
Employees can view only their own claims and the documents attached to them.
Managers can view only the claims assigned to them for review.
HR Benefits reviewers can view and review claims across the whole program.
Payroll can view the information needed to reconcile and confirm payments (such as employee, approved amount, and payment status). Payroll cannot change review decisions.
A user who tries to open a claim outside their role's access is denied, and none of the claim's details are shown.

PBI #6: Feature: Search and Filter Claims

User Story
As an HR Benefits reviewer, I want to find claims by employee, term, and status so that I can manage the program's workload and follow up on payments.

Acceptance Criteria
HR Benefits can search for claims by employee.
HR Benefits can filter claims by term.
HR Benefits can filter claims by status (for example Draft, Submitted, Returned for Correction, Approved – Awaiting Payment, Paid, Declined).
HR Benefits can view a list of approved claims that are still awaiting payment.
Search and filter results show each claim's employee, term, status, and current amounts, and the user can open any result to see the full claim.

PBI #7: Feature: Claim Action History

User Story
As authorized staff, I want to see a history of every action taken on a claim so that the process can be audited and responsibility is clear.

Acceptance Criteria
The system records each key action on a claim: submitted, returned, endorsed, decided, declined, and payment confirmed.
Each history entry shows who took the action and the date and time it happened.
Each history entry includes the reason when one applies (such as returns, declines, and reduced or denied amounts).
History entries cannot be edited or deleted after they are recorded.
Only authorized staff can view a claim's full action history.

