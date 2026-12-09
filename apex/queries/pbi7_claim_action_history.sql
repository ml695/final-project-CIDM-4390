-- Copied from db/queries/pbi7_claim_action_history.sql by apex/build_install.ps1. Do not edit here.
-- Page sources: paste each query into its APEX region, LOV or process.
-- Not an install script: the binds (:P10_...) only work inside APEX pages.

-- =====================================================================
-- PBI #7: Claim Action History
-- Region sources and setup for the pages that show a claim's full action
-- history to authorized staff (HR Benefits).
-- Needs db/tables/08_action_history.sql.
--
-- Page numbers are placeholders: change them to match your app.
--   Page 31 - Claim Details   (HR Benefits, PBI #5): new "Action History" region
--   Page 50 - Action History  (HR Benefits, new): every action on every claim
--
-- Acceptance criteria and where they are met:
--   Each key action recorded      claims_api.log_action, called by every
--                                 action (see 08_action_history.sql)
--   Who and when                  actor_name, acted_at
--   Reason when one applies       reason; required by cah_reason_required_ck
--   Can't be edited or deleted    claim_action_history_lock_trg (UPDATE,
--                                 DELETE), claim_action_history_ddl_trg
--                                 (TRUNCATE)
--   Only authorized staff         IS_HR_BENEFITS on the pages, and
--                                 claim_action_history_v returns no rows to
--                                 anyone else
-- =====================================================================


-- =====================================================================
-- 1. Page 31: Action History (Classic Report)
-- Authorization: IS_HR_BENEFITS (PBI #5).
-- Page 31's Before Header check (PBI #5) already denies a claim outside
-- the user's access.
-- No Data Found message: "No actions have been recorded on this claim yet."
-- Column formatting:
--   ACTED_AT  format mask "DD-MON-YYYY HH12:MIPM"
--   REASON    Escape special characters: On
-- =====================================================================
select h.acted_at,
       h.action_label                                     as action,
       h.actor_name || ' (' || h.acted_as || ')'          as taken_by,
       case
           when h.from_status = h.to_status then h.to_status_label
           else h.from_status_label || ' -> ' || h.to_status_label
       end                                                as status_change,
       h.reason
  from claim_action_history_v h
 where h.claim_id = :P31_CLAIM_ID
 order by h.acted_at, h.history_id;


-- =====================================================================
-- 2. Page 50: Action History (Interactive Report)
-- Every action on every claim, newest first, for audit.
-- Authorization: IS_HR_BENEFITS. Navigation entry "Action History" with
-- the same scheme.
-- Saved report filters to add as defaults (Actions > Save Report > as
-- Alternative):
--   "Returns and declines"  ACTION_CODE in RETURNED, DECLINED
--   "Reduced or denied"     ACTION_CODE = DECIDED and REASON not like 'Approved in full%'
--   "Payments"              ACTED_AS = Payroll
-- Link column: CLAIM_ID -> page 31, set P31_CLAIM_ID = #CLAIM_ID#.
-- The Interactive Report gives search and filters by employee, term,
-- action, person and date without extra page items.
-- =====================================================================
select h.history_id,
       h.claim_id,
       h.sap_employee_no,
       h.employee_name,
       h.school_name,
       h.term_name,
       h.acted_at,
       h.action_code,
       h.action_label,
       h.actor_name,
       h.acted_as,
       h.from_status_label,
       h.to_status_label,
       h.reason
  from claim_action_history_v h
 order by h.acted_at desc, h.history_id desc;


-- =====================================================================
-- 3. Page 50: Who has acted on claims, and how often (Classic Report or
-- chart), to see where responsibility sits.
-- =====================================================================
select h.actor_name,
       h.acted_as,
       h.action_label,
       count(*)          as actions,
       min(h.acted_at)   as first_action,
       max(h.acted_at)   as last_action
  from claim_action_history_v h
 group by h.actor_name, h.acted_as, h.action_label
 order by h.actor_name, h.acted_as, h.action_label;


-- =====================================================================
-- 4. Claims with no movement: the last action on each open claim and how
-- long ago it was. Optional region on page 50.
-- =====================================================================
select h.claim_id,
       h.employee_name,
       h.term_name,
       c.status_code,
       h.action_label                                     as last_action,
       h.actor_name                                       as last_action_by,
       h.acted_at                                         as last_action_at,
       trunc(sysdate) - trunc(cast(h.acted_at as date))  as days_since
  from (select v.*,
               row_number() over (partition by v.claim_id
                                  order by v.acted_at desc, v.history_id desc) as rn
          from claim_action_history_v v) h
  join claim c on c.claim_id = h.claim_id
 where h.rn = 1
   and c.closed_at is null
 order by days_since desc;


-- =====================================================================
-- Smoke test (SQL Workshop > SQL Commands)
-- Needs db/data/01_ to 06_test_data*.sql. Everything is rolled back.
-- Set c_app_id to your application's ID.
-- Expected:
--   1. TBROOKS (HR Benefits) sees Jordan's Fall 2025 history: 6 entries,
--      each with who, when, and the reason on the return and decision.
--   2. JREYES, CMORGAN, MALVAREZ and SOKAFOR see no history rows.
--   3. Updating or deleting a history entry fails with ORA-20100.
--   4. A return with no reason is rejected (ORA-02290).
--   5. SOKAFOR records Casey's payment; TBROOKS then sees a new
--      "Payment confirmed" entry by Sam Okafor, timed just now.
-- =====================================================================
/*
declare
    c_app_id  constant number := 100;   -- change to your app ID

    l_jordan  claim.claim_id%type;     -- Jordan, Fall 2025, paid
    l_casey   claim.claim_id%type;     -- Casey, Fall 2025, approved
    l_count   pls_integer;
    l_signed  boolean := false;

    procedure sign_in (p_user in varchar2)
    is
    begin
        if l_signed then
            apex_session.delete_session;
        end if;
        apex_session.create_session(p_app_id => c_app_id, p_page_id => 1, p_username => p_user);
        l_signed := true;
    end sign_in;
begin
    select c.claim_id into l_jordan
      from claim c join employee e on e.employee_id = c.employee_id
     where e.sap_employee_no = 'E1001' and c.term_name = 'Fall 2025';

    select c.claim_id into l_casey
      from claim c join employee e on e.employee_id = c.employee_id
     where e.sap_employee_no = 'E1002' and c.term_name = 'Fall 2025';

    -- 1. Authorized staff see the full history.
    sign_in('TBROOKS');
    select count(*) into l_count from claim_action_history_v where claim_id = l_jordan;
    dbms_output.put_line('TBROOKS sees ' || l_count || ' entries (expect 6)');
    for r in (select acted_at, action_label, actor_name, acted_as, reason
                from claim_action_history_v
               where claim_id = l_jordan
               order by acted_at, history_id) loop
        dbms_output.put_line('  ' || to_char(r.acted_at, 'YYYY-MM-DD HH24:MI') || '  '
                             || rpad(r.action_label, 30) || rpad(r.actor_name || ' (' || r.acted_as || ')', 30)
                             || r.reason);
    end loop;

    -- 2. Everyone else sees nothing.
    for u in (select column_value as username
                from table(apex_t_varchar2('JREYES', 'CMORGAN', 'MALVAREZ', 'SOKAFOR'))) loop
        sign_in(u.username);
        select count(*) into l_count from claim_action_history_v;
        dbms_output.put_line(rpad(u.username, 10) || 'sees ' || l_count || ' entries (expect 0)');
    end loop;

    -- 3. History can't be edited or deleted.
    begin
        update claim_action_history set reason = 'Edited' where claim_id = l_jordan;
        dbms_output.put_line('FAIL: update allowed');
    exception
        when others then
            dbms_output.put_line('OK (update): ' || sqlerrm);
    end;
    begin
        delete from claim_action_history where claim_id = l_jordan;
        dbms_output.put_line('FAIL: delete allowed');
    exception
        when others then
            dbms_output.put_line('OK (delete): ' || sqlerrm);
    end;

    -- 4. A reason is required where one applies.
    begin
        insert into claim_action_history (claim_id, action_code, from_status, to_status, actor_id)
        select l_casey, 'RETURNED', 'ENDORSED', 'RETURNED', employee_id
          from employee where sap_employee_no = 'E2001';
        dbms_output.put_line('FAIL: return without a reason accepted');
    exception
        when others then
            dbms_output.put_line('OK (no reason): ' || sqlerrm);
    end;

    -- 5. A real action is recorded with who and when.
    sign_in('SOKAFOR');
    claims_api.record_payment(l_casey, 640, trunc(sysdate), 'PR-TEST-0700');

    sign_in('TBROOKS');
    for r in (select action_label, actor_name, acted_at, reason
                from claim_action_history_v
               where claim_id = l_casey
               order by acted_at desc, history_id desc
               fetch first 1 row only) loop
        dbms_output.put_line('Latest on Casey: ' || r.action_label || ' by ' || r.actor_name
                             || ' at ' || to_char(r.acted_at, 'YYYY-MM-DD HH24:MI:SS')
                             || ' - ' || r.reason);
    end loop;

    apex_session.delete_session;
    rollback;
end;
*/

-- TRUNCATE check: run on its own. TRUNCATE commits whatever is pending
-- before it runs, so don't run it inside the test above.
-- Expected: ORA-20101 Claim history cannot be changed or deleted.
/*
begin
    execute immediate 'truncate table claim_action_history';
    dbms_output.put_line('FAIL: truncate allowed');
exception
    when others then
        dbms_output.put_line('OK (truncate): ' || sqlerrm);
end;
*/
