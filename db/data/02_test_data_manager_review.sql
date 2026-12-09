-- =====================================================================
-- Fictional test data for PBI #2. Run after 01_test_data.sql.
--
-- Adds a claim from Casey Morgan that is already submitted and waiting for
-- Maria Alvarez (MALVAREZ), Casey's manager. Sign in as Maria, or point her
-- apex_username at your own login, to see it on the Claims to Review page:
--   update employee set apex_username = 'YOUR_USERNAME' where sap_employee_no = 'E0100';
-- The documents are empty placeholder files.
-- =====================================================================

insert into claim (employee_id, school_id, term_name, term_start_date, term_end_date,
                   status_code, assignee_id, assignee_role, submitted_at)
select e.employee_id, s.school_id, 'Spring 2026', date '2026-01-12', date '2026-05-08',
       'SUBMITTED', e.manager_id, 'MANAGER', timestamp '2026-05-20 09:15:00'
  from employee e, school s
 where e.sap_employee_no = 'E1002'
   and s.school_name     = 'Mesa Community College';

insert into claim_course (claim_id, course_number, course_title, cost_paid, job_relation)
select c.claim_id, 'BUSI 1301', 'Business Principles', 640.00,
       'Required course in my Business Administration degree, which supports my move into a supervisor role.'
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1002' and c.term_name = 'Spring 2026';

insert into claim_course (claim_id, course_number, course_title, cost_paid, job_relation)
select c.claim_id, 'ARTS 1316', 'Drawing I', 585.00,
       'Elective.'
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1002' and c.term_name = 'Spring 2026';

-- One receipt and one grade report, each covering both courses.
insert into claim_document (claim_id, doc_type_code, file_name, mime_type, file_content)
select c.claim_id, 'RECEIPT', 'spring-2026-receipt.pdf', 'application/pdf', empty_blob()
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1002' and c.term_name = 'Spring 2026';

insert into claim_document (claim_id, doc_type_code, file_name, mime_type, file_content)
select c.claim_id, 'GRADE_REPORT', 'spring-2026-grades.pdf', 'application/pdf', empty_blob()
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1002' and c.term_name = 'Spring 2026';

insert into claim_document_course (document_id, course_id)
select d.document_id, cc.course_id
  from claim c
  join employee e        on e.employee_id = c.employee_id
  join claim_document d  on d.claim_id    = c.claim_id
  join claim_course cc   on cc.claim_id   = c.claim_id
 where e.sap_employee_no = 'E1002' and c.term_name = 'Spring 2026';

insert into claim_action_history (claim_id, action_code, from_status, to_status, actor_id, acted_at)
select c.claim_id, 'SUBMITTED', 'DRAFT', 'SUBMITTED', c.employee_id, c.submitted_at
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1002' and c.term_name = 'Spring 2026';

commit;
