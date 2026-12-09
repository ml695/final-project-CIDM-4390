-- =====================================================================
-- Fictional test data for PBI #1. Never real employee records.
--
-- apex_username must match an APEX user in your workspace (upper case).
-- To test as yourself, set one employee's apex_username to your own
-- workspace username, for example:
--   update employee set apex_username = 'YOUR_USERNAME' where sap_employee_no = 'E1001';
-- =====================================================================

-- A manager with two direct reports, and an HR Benefits reviewer.
insert into employee (sap_employee_no, first_name, last_name, email, apex_username, manager_id, hire_date)
values ('E0100', 'Maria', 'Alvarez', 'maria.alvarez@example.com', 'MALVAREZ', null, date '2015-03-02');

insert into employee (sap_employee_no, first_name, last_name, email, apex_username, manager_id, hire_date)
values ('E1001', 'Jordan', 'Reyes', 'jordan.reyes@example.com', 'JREYES',
        (select employee_id from employee where sap_employee_no = 'E0100'), date '2022-06-13');

insert into employee (sap_employee_no, first_name, last_name, email, apex_username, manager_id, hire_date)
values ('E1002', 'Casey', 'Morgan', 'casey.morgan@example.com', 'CMORGAN',
        (select employee_id from employee where sap_employee_no = 'E0100'), date '2024-01-08');

insert into employee (sap_employee_no, first_name, last_name, email, apex_username, manager_id, hire_date)
values ('E2001', 'Taylor', 'Brooks', 'taylor.brooks@example.com', 'TBROOKS', null, date '2018-09-17');

-- An employee with no manager on record: submit must be blocked.
insert into employee (sap_employee_no, first_name, last_name, email, apex_username, manager_id, hire_date)
values ('E1003', 'Riley', 'Chen', 'riley.chen@example.com', 'RCHEN', null, date '2023-02-20');

-- Fictional schools.
insert into school (school_name, is_accredited) values ('Plains State University', 'Y');
insert into school (school_name, is_accredited) values ('Mesa Community College',  'Y');
insert into school (school_name, is_accredited) values ('Quickdegree Online Institute', 'N');

-- A draft for Jordan with two courses and no documents yet:
-- the "Before you submit" checklist should ask for a receipt and grade report.
insert into claim (employee_id, school_id, term_name, term_start_date, term_end_date, assignee_id, assignee_role)
select e.employee_id, s.school_id, 'Fall 2026', date '2026-08-24', date '2026-12-11', e.employee_id, 'EMPLOYEE'
  from employee e, school s
 where e.sap_employee_no = 'E1001'
   and s.school_name     = 'Plains State University';

insert into claim_course (claim_id, course_number, course_title, cost_paid, job_relation)
select c.claim_id, 'ACCT 2301', 'Principles of Financial Accounting', 1250.00,
       'I reconcile vendor invoices; this course covers the ledger work I do daily.'
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Fall 2026';

insert into claim_course (claim_id, course_number, course_title, cost_paid, job_relation)
select c.claim_id, 'BCIS 3610', 'Business Database Systems', 1325.50, null
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Fall 2026';

commit;
