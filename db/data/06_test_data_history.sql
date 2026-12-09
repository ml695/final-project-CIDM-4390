-- =====================================================================
-- Fictional test data for PBI #7. Run after 01_ to 05_test_data*.sql and
-- db/tables/08_action_history.sql.
--
-- Earlier scripts created Jordan's Fall 2025 (paid) and Spring 2026
-- (approved) claims without their full history. This adds it, so the
-- history page has a complete trail to show:
--
-- Jordan Reyes, Fall 2025, Plains State University (paid $3,900.00):
--   Dec 19  Submitted               Jordan Reyes
--   Dec 22  Returned for correction Maria Alvarez   (question)
--   Dec 23  Resubmitted             Jordan Reyes    (answer)
--   Dec 29  Endorsed by manager     Maria Alvarez
--   Jan  5  Decided by HR Benefits  Taylor Brooks   (amounts)
--   Jan 16  Payment confirmed       Sam Okafor      (amount, date, reference)
--
-- Jordan Reyes, Spring 2026, Plains State University (approved $1,180.00):
--   May 15  Submitted, May 18 Endorsed, May 27 Decided
--
-- Sign in as Taylor Brooks (TBROOKS, HR Benefits) to see the history, or
-- point Taylor's apex_username at your own login:
--   update employee set apex_username = 'YOUR_USERNAME' where sap_employee_no = 'E2001';
-- =====================================================================

-- ---------------------------------------------------------------------
-- Jordan, Fall 2025.
-- ---------------------------------------------------------------------
insert into claim_action_history (claim_id, action_code, from_status, to_status, actor_id, acted_at)
select c.claim_id, 'SUBMITTED', 'DRAFT', 'SUBMITTED', c.employee_id, c.submitted_at
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Fall 2025';

insert into claim_action_history (claim_id, action_code, from_status, to_status, actor_id, reason, acted_at)
select c.claim_id, 'RETURNED', 'SUBMITTED', 'RETURNED', e.manager_id,
       'How does Programming Fundamentals (BCIS 2310) connect to your work in Accounts Payable?',
       timestamp '2025-12-22 11:30:00'
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Fall 2025';

insert into claim_action_history (claim_id, action_code, from_status, to_status, actor_id, reason, acted_at)
select c.claim_id, 'RESUBMITTED', 'RETURNED', 'SUBMITTED', c.employee_id,
       'I maintain the spreadsheets and macros our team uses for invoice matching; the course covers the VBA I write.',
       timestamp '2025-12-23 08:45:00'
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Fall 2025';

insert into claim_action_history (claim_id, action_code, from_status, to_status, actor_id, reason, acted_at)
select c.claim_id, 'ENDORSED', 'SUBMITTED', 'ENDORSED', e.manager_id,
       'Both courses support Jordan''s invoice-matching and cost-reporting work.',
       timestamp '2025-12-29 10:10:00'
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Fall 2025';

insert into claim_action_history (claim_id, action_code, from_status, to_status, actor_id, reason, acted_at)
select c.claim_id, 'DECIDED', 'ENDORSED', 'APPROVED', c.hr_reviewer_id,
       'Approved in full: $3,900.00 of $3,900.00.', c.decided_at
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Fall 2025';

insert into claim_action_history (claim_id, action_code, from_status, to_status, actor_id, reason, acted_at)
select c.claim_id, 'PAYMENT_CONFIRMED', 'APPROVED', 'PAID', c.payment_recorded_by_id,
       'Paid $3,900.00 on January 15, 2026, reference PR-2026-0115-0042.', c.payment_recorded_at
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Fall 2025';

-- ---------------------------------------------------------------------
-- Jordan, Spring 2026.
-- ---------------------------------------------------------------------
insert into claim_action_history (claim_id, action_code, from_status, to_status, actor_id, acted_at)
select c.claim_id, 'SUBMITTED', 'DRAFT', 'SUBMITTED', c.employee_id, c.submitted_at
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Spring 2026';

insert into claim_action_history (claim_id, action_code, from_status, to_status, actor_id, acted_at)
select c.claim_id, 'ENDORSED', 'SUBMITTED', 'ENDORSED', e.manager_id, timestamp '2026-05-18 09:05:00'
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Spring 2026';

insert into claim_action_history (claim_id, action_code, from_status, to_status, actor_id, reason, acted_at)
select c.claim_id, 'DECIDED', 'ENDORSED', 'APPROVED',
       (select employee_id from employee where sap_employee_no = 'E2001'),
       'Approved in full: $1,180.00 of $1,180.00.', timestamp '2026-05-27 14:00:00'
  from claim c join employee e on e.employee_id = c.employee_id
 where e.sap_employee_no = 'E1001' and c.term_name = 'Spring 2026';

commit;
