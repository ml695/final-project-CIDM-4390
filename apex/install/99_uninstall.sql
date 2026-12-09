-- =====================================================================
-- Tuition Reimbursement: remove every object, so 01_schema.sql can be
-- run again on a clean schema.
--
-- DELETES ALL CLAIM DATA, including the action history.
--
-- Run in SQL Workshop > SQL Scripts, or use it as the Deinstallation
-- Script under App Builder > (app) > Supporting Objects.
-- Safe to run more than once: objects that don't exist are skipped.
-- =====================================================================
declare
    type t_names is table of varchar2(128);

    l_views   t_names := t_names(
        'claim_action_history_v', 'payment_issue_v', 'claim_course_review_v',
        'payroll_claim_v', 'claim_document_secure_v', 'claim_course_secure_v',
        'claim_secure_v', 'claim_summary_v');

    -- Children first. The table triggers go with their tables.
    l_tables  t_names := t_names(
        'claim_action_history', 'claim_payment_issue', 'claim_return_snapshot',
        'claim_document_course', 'claim_document', 'claim_course',
        'employee_role', 'claim', 'app_role', 'policy_setting',
        'school', 'employee', 'document_type', 'claim_status');

    procedure drop_object (p_type in varchar2, p_name in varchar2)
    is
        e_missing_table    exception;
        e_missing_object   exception;
        e_missing_trigger  exception;
        pragma exception_init(e_missing_table,   -942);
        pragma exception_init(e_missing_object,  -4043);
        pragma exception_init(e_missing_trigger, -4080);
    begin
        execute immediate 'drop ' || p_type || ' ' || p_name
            || case p_type when 'table' then ' cascade constraints purge' end;
    exception
        when e_missing_table or e_missing_object or e_missing_trigger then
            null;
    end drop_object;
begin
    -- Schema-level trigger: it isn't dropped with its table.
    drop_object('trigger', 'claim_action_history_ddl_trg');

    for i in 1 .. l_views.count loop
        drop_object('view', l_views(i));
    end loop;

    drop_object('package', 'claims_api');
    drop_object('package', 'claims_access');

    for i in 1 .. l_tables.count loop
        drop_object('table', l_tables(i));
    end loop;
end;
/
