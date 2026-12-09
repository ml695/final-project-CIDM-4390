-- =====================================================================
-- Fictional test data for PBI #5. Run after 01_ and 02_test_data*.sql
-- and db/tables/04_secure_views.sql.
--
-- Who is who after this script:
--   JREYES   Jordan Reyes   Employee (Maria's report)
--   CMORGAN  Casey Morgan   Employee (Maria's report)
--   MALVAREZ Maria Alvarez  Manager (derived from her direct reports)
--   TBROOKS  Taylor Brooks  HR Benefits
--   SOKAFOR  Sam Okafor     Payroll
--   RCHEN    Riley Chen     Employee with no manager
--
-- Adds one approved claim for Jordan that is awaiting payment, so the
-- Payroll page has a row. To test a role as yourself, point that person's
-- apex_username at your own login, for example:
--   update employee set apex_username = 'YOUR_USERNAME' where sap_employee_no = 'E3001';
-- =====================================================================

insert into employee (sap_employee_no, first_name, last_name, email, apex_username, manager_id, hire_date)
values ('E3001', 'Sam', 'Okafor', 'sam.okafor@example.com', 'SOKAFOR', null, date '2019-04-01');

insert into employee_role (employee_id, role_code)
select employee_id, 'HR_BENEFITS' from employee where sap_employee_no = 'E2001';

insert into employee_role (employee_id, role_code)
select employee_id, 'PAYROLL' from employee where sap_employee_no = 'E3001';

-- Jordan, Spring 2026: approved by HR Benefits, waiting for Payroll.
insert into claim (employee_id, school_id, term_name, term_start_date, term_end_date,
                   status_code, assignee_id, assignee_role, submitted_at, approved_amount)
select e.employee_id, s.school_id, 'Spring 2026', date '2026-01-12', date '2026-05-08',
       'APPROVED', null, 'PAYROLL', timestamp '2026-05-15 14:30:00', 1180.00
  from employee e, school s
 where e.sap_employee_no = 'E1001'
   and s.school_name     = 'Plains State University';

insert into claim_course (claim_id, course_number, course_title, cost_paid, job_relation)
select c.claim_id, 'MGMT 3330', 'Organizational Behavior', 1180.00,
       'I lead a team of four; this course covers motivation and team dynamics.'
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Spring 2026';

insert into claim_document (claim_id, doc_type_code, file_name, mime_type, file_content)
select c.claim_id, 'RECEIPT', 'spring-2026-receipt.pdf', 'application/pdf', empty_blob()
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Spring 2026';

insert into claim_document_course (document_id, course_id)
select d.document_id, cc.course_id
  from claim c
  join employee e        on e.employee_id = c.employee_id
  join claim_document d  on d.claim_id    = c.claim_id
  join claim_course cc   on cc.claim_id   = c.claim_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Spring 2026';

commit;
