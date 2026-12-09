-- =====================================================================
-- Fictional test data for PBI #3. Run after 01_ to 03_test_data*.sql and
-- db/tables/06_hr_review_views.sql.
--
-- Jordan Reyes (JREYES) at Plains State University, Academic Year 2025-2026:
--   Fall 2025    paid      $3,900.00   (added here)
--   Spring 2026  approved  $1,180.00   (from 03_test_data_roles.sql)
--   Summer 2026  endorsed, waiting for HR Benefits (added here)
-- So $2,920.00 of the $8,000 Annual Limit is left for Summer 2026, less
-- than its $4,000 Term Limit, and MGMT 3330 is flagged as a duplicate of
-- the Spring 2026 claim.
--
-- Sign in as Taylor Brooks (TBROOKS, HR Benefits) to see it on Claims to
-- Verify, or point Taylor's apex_username at your own login:
--   update employee set apex_username = 'YOUR_USERNAME' where sap_employee_no = 'E2001';
-- The documents are empty placeholder files.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Jordan, Fall 2025: decided and paid.
-- ---------------------------------------------------------------------
insert into claim (employee_id, school_id, term_name, term_start_date, term_end_date,
                   status_code, assignee_id, assignee_role, submitted_at,
                   approved_amount, paid_amount, paid_on, payment_reference,
                   eligibility_verified, decision_code, decided_at, hr_reviewer_id, closed_at)
select e.employee_id, s.school_id, 'Fall 2025', date '2025-08-25', date '2025-12-12',
       'PAID', null, null, timestamp '2025-12-19 10:00:00',
       3900.00, 3900.00, date '2026-01-15', 'PR-2026-0115-0042',
       'Y', 'APPROVED', timestamp '2026-01-05 15:20:00',
       (select employee_id from employee where sap_employee_no = 'E2001'),
       timestamp '2026-01-16 08:00:00'
  from employee e, school s
 where e.sap_employee_no = 'E1001'
   and s.school_name     = 'Plains State University';

insert into claim_course (claim_id, course_number, course_title, cost_paid, job_relation,
                          payment_verified, final_grade, grade_passing, eligible_cost, approved_amount)
select c.claim_id, 'BCIS 2310', 'Programming Fundamentals', 1950.00,
       'I maintain the spreadsheets and macros our team uses for invoice matching.',
       'Y', 'A', 'Y', 1950.00, 1950.00
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Fall 2025';

insert into claim_course (claim_id, course_number, course_title, cost_paid, job_relation,
                          payment_verified, final_grade, grade_passing, eligible_cost, approved_amount)
select c.claim_id, 'ACCT 2302', 'Principles of Managerial Accounting', 1950.00,
       'Part of my accounting degree; I prepare the monthly cost reports for my department.',
       'Y', 'B+', 'Y', 1950.00, 1950.00
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Fall 2025';

-- ---------------------------------------------------------------------
-- Jordan, Summer 2026: endorsed by Maria, waiting for HR Benefits.
-- ---------------------------------------------------------------------
insert into claim (employee_id, school_id, term_name, term_start_date, term_end_date,
                   status_code, assignee_id, assignee_role, submitted_at)
select e.employee_id, s.school_id, 'Summer 2026', date '2026-06-01', date '2026-07-31',
       'ENDORSED', null, 'HR_BENEFITS', timestamp '2026-08-10 09:00:00'
  from employee e, school s
 where e.sap_employee_no = 'E1001'
   and s.school_name     = 'Plains State University';

insert into claim_course (claim_id, course_number, course_title, cost_paid, job_relation)
select c.claim_id, 'BCIS 4330', 'Systems Analysis and Design', 2100.00,
       'I am the business contact for our new invoicing system and write its requirements.'
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Summer 2026';

insert into claim_course (claim_id, course_number, course_title, cost_paid, job_relation)
select c.claim_id, 'FINA 3320', 'Corporate Finance', 1600.00,
       'Required for my accounting degree; I help forecast our department budget.'
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Summer 2026';

-- Already claimed (and approved) on the Spring 2026 claim: flagged.
insert into claim_course (claim_id, course_number, course_title, cost_paid, job_relation)
select c.claim_id, 'MGMT 3330', 'Organizational Behavior', 1180.00,
       'I lead a team of four; this course covers motivation and team dynamics.'
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Summer 2026';

-- One receipt and one grade report, each covering every course.
insert into claim_document (claim_id, doc_type_code, file_name, mime_type, file_content)
select c.claim_id, 'RECEIPT', 'summer-2026-receipt.pdf', 'application/pdf', empty_blob()
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Summer 2026';

insert into claim_document (claim_id, doc_type_code, file_name, mime_type, file_content)
select c.claim_id, 'GRADE_REPORT', 'summer-2026-grades.pdf', 'application/pdf', empty_blob()
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Summer 2026';

insert into claim_document_course (document_id, course_id)
select d.document_id, cc.course_id
  from claim c
  join employee e        on e.employee_id = c.employee_id
  join claim_document d  on d.claim_id    = c.claim_id
  join claim_course cc   on cc.claim_id   = c.claim_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Summer 2026';

insert into claim_action_history (claim_id, action_code, from_status, to_status, actor_id, acted_at)
select c.claim_id, 'SUBMITTED', 'DRAFT', 'SUBMITTED', c.employee_id, c.submitted_at
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Summer 2026';

insert into claim_action_history (claim_id, action_code, from_status, to_status, actor_id, reason, acted_at)
select c.claim_id, 'ENDORSED', 'SUBMITTED', 'ENDORSED', e.manager_id,
       'All three courses support Jordan''s role in the invoicing project.',
       timestamp '2026-08-12 13:45:00'
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Summer 2026';

commit;
