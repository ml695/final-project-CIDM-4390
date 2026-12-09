-- =====================================================================
-- Tuition Reimbursement: check the install
-- Run after 01_schema.sql (and 02_test_data.sql) in
--   SQL Workshop > SQL Scripts, or paste one query at a time into
--   SQL Workshop > SQL Commands.
-- Changes nothing.
-- =====================================================================

-- 1. Every object exists. Expected: 14 tables, 8 views, 2 packages,
--    2 package bodies, 4 triggers.
select object_type, count(*) as objects
  from user_objects
 where object_name in (
        'CLAIM_STATUS', 'DOCUMENT_TYPE', 'EMPLOYEE', 'SCHOOL', 'CLAIM', 'CLAIM_COURSE',
        'CLAIM_DOCUMENT', 'CLAIM_DOCUMENT_COURSE', 'CLAIM_ACTION_HISTORY', 'APP_ROLE',
        'EMPLOYEE_ROLE', 'POLICY_SETTING', 'CLAIM_RETURN_SNAPSHOT', 'CLAIM_PAYMENT_ISSUE',
        'CLAIM_SUMMARY_V', 'CLAIM_SECURE_V', 'CLAIM_COURSE_SECURE_V', 'CLAIM_DOCUMENT_SECURE_V',
        'PAYROLL_CLAIM_V', 'CLAIM_COURSE_REVIEW_V', 'PAYMENT_ISSUE_V', 'CLAIM_ACTION_HISTORY_V',
        'CLAIMS_ACCESS', 'CLAIMS_API',
        'CLAIM_ACTION_HISTORY_LOCK_TRG', 'CLAIM_ACTION_HISTORY_DDL_TRG',
        'CLAIM_DECISION_GUARD_TRG', 'CLAIM_COURSE_DECISION_GUARD_TRG')
 group by object_type
 order by object_type;

-- 2. Nothing is invalid. Expected: no rows.
select object_type, object_name, status
  from user_objects
 where status <> 'VALID'
 order by object_type, object_name;

-- 3. Compile errors, if step 2 found any. Expected: no rows.
select name, type, line, position, text
  from user_errors
 order by name, type, sequence;

-- 4. Lookup and test data rows.
--    Expected after 02_test_data.sql: claim_status 7, document_type 3,
--    app_role 2, policy_setting 3, employee 6, employee_role 2, school 3,
--    claim 6, claim_course 11, claim_document 7, claim_document_course 13,
--    claim_payment_issue 1, claim_action_history 16.
--    Without test data: the lookups only, and 0 for the rest.
select 'claim_status'         as table_name, count(*) as row_count from claim_status         union all
select 'document_type',                      count(*)              from document_type        union all
select 'app_role',                           count(*)              from app_role             union all
select 'policy_setting',                     count(*)              from policy_setting       union all
select 'employee',                           count(*)              from employee             union all
select 'employee_role',                      count(*)              from employee_role        union all
select 'school',                             count(*)              from school               union all
select 'claim',                              count(*)              from claim                union all
select 'claim_course',                       count(*)              from claim_course         union all
select 'claim_document',                     count(*)              from claim_document       union all
select 'claim_document_course',              count(*)              from claim_document_course union all
select 'claim_payment_issue',                count(*)              from claim_payment_issue  union all
select 'claim_action_history',               count(*)              from claim_action_history;

-- 5. Claims by status (from the test data):
--    Draft 1, Submitted 1, Endorsed - HR Review 1,
--    Approved - Awaiting Payment 2, Paid 1.
select st.status_label, count(c.claim_id) as claims
  from claim_status st
  left join claim c on c.status_code = st.status_code
 group by st.status_label, st.sort_order
 order by st.sort_order;
