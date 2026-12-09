-- =====================================================================
-- Fictional test data for PBI #4. Run after 01_ to 04_test_data*.sql and
-- db/tables/07_payment.sql.
--
-- Claims awaiting payment after this script:
--   Jordan Reyes, Spring 2026   $1,180.00   (from 03_test_data_roles.sql)
--   Casey Morgan, Fall 2025       $640.00   (added here) with an open
--                                           payment issue: the direct
--                                           deposit was rejected
-- Already paid: Jordan, Fall 2025, $3,900.00 (from 04_test_data_hr_review.sql).
--
-- Sign in as Sam Okafor (SOKAFOR, Payroll) to see them on Payments, or
-- point Sam's apex_username at your own login:
--   update employee set apex_username = 'YOUR_USERNAME' where sap_employee_no = 'E3001';
-- =====================================================================

-- ---------------------------------------------------------------------
-- Casey, Fall 2025 at Mesa Community College: approved by HR Benefits.
-- ---------------------------------------------------------------------
insert into claim (employee_id, school_id, term_name, term_start_date, term_end_date,
                   status_code, assignee_id, assignee_role, submitted_at, approved_amount,
                   eligibility_verified, decision_code, decided_at, hr_reviewer_id)
select e.employee_id, s.school_id, 'Fall 2025', date '2025-08-25', date '2025-12-12',
       'APPROVED', null, 'PAYROLL', timestamp '2025-12-18 11:15:00', 640.00,
       'Y', 'APPROVED', timestamp '2026-01-09 10:30:00',
       (select employee_id from employee where sap_employee_no = 'E2001')
  from employee e, school s
 where e.sap_employee_no = 'E1002'
   and s.school_name     = 'Mesa Community College';

insert into claim_course (claim_id, course_number, course_title, cost_paid, job_relation,
                          payment_verified, final_grade, grade_passing, eligible_cost, approved_amount)
select c.claim_id, 'ITSC 1305', 'Introduction to PC Operating Systems', 640.00,
       'I support the plant floor workstations and handle first-line PC issues.',
       'Y', 'B', 'Y', 640.00, 640.00
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1002' and c.term_name = 'Fall 2025';

insert into claim_document (claim_id, doc_type_code, file_name, mime_type, file_content)
select c.claim_id, 'RECEIPT', 'fall-2025-receipt.pdf', 'application/pdf', empty_blob()
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1002' and c.term_name = 'Fall 2025';

insert into claim_document (claim_id, doc_type_code, file_name, mime_type, file_content)
select c.claim_id, 'GRADE_REPORT', 'fall-2025-grades.pdf', 'application/pdf', empty_blob()
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1002' and c.term_name = 'Fall 2025';

insert into claim_document_course (document_id, course_id)
select d.document_id, cc.course_id
  from claim c
  join employee e        on e.employee_id = c.employee_id
  join claim_document d  on d.claim_id    = c.claim_id
  join claim_course cc   on cc.claim_id   = c.claim_id
 where e.sap_employee_no = 'E1002' and c.term_name = 'Fall 2025';

-- History: submitted, endorsed, decided, payment failed.
insert into claim_action_history (claim_id, action_code, from_status, to_status, actor_id, acted_at)
select c.claim_id, 'SUBMITTED', 'DRAFT', 'SUBMITTED', c.employee_id, c.submitted_at
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1002' and c.term_name = 'Fall 2025';

insert into claim_action_history (claim_id, action_code, from_status, to_status, actor_id, acted_at)
select c.claim_id, 'ENDORSED', 'SUBMITTED', 'ENDORSED', e.manager_id, timestamp '2025-12-22 09:40:00'
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1002' and c.term_name = 'Fall 2025';

insert into claim_action_history (claim_id, action_code, from_status, to_status, actor_id, reason, acted_at)
select c.claim_id, 'DECIDED', 'ENDORSED', 'APPROVED', c.hr_reviewer_id,
       'Approved in full: $640.00 of $640.00.', c.decided_at
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1002' and c.term_name = 'Fall 2025';

insert into claim_payment_issue (claim_id, issue_note, reported_by_id, reported_at)
select c.claim_id,
       'Direct deposit rejected by the bank: account closed. Casey asked to update banking details in SAP.',
       (select employee_id from employee where sap_employee_no = 'E3001'),
       timestamp '2026-01-30 16:05:00'
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1002' and c.term_name = 'Fall 2025';

insert into claim_action_history (claim_id, action_code, from_status, to_status, actor_id, reason, acted_at)
select c.claim_id, 'PAYMENT_FAILED', 'APPROVED', 'APPROVED', i.reported_by_id, i.issue_note, i.reported_at
  from claim c
  join employee e            on e.employee_id = c.employee_id
  join claim_payment_issue i on i.claim_id    = c.claim_id
 where e.sap_employee_no = 'E1002' and c.term_name = 'Fall 2025';

-- Jordan's paid Fall 2025 claim: who recorded the payment.
update claim
   set payment_recorded_by_id = (select employee_id from employee where sap_employee_no = 'E3001'),
       payment_recorded_at    = timestamp '2026-01-16 08:00:00'
 where status_code = 'PAID'
   and payment_reference = 'PR-2026-0115-0042';

commit;
