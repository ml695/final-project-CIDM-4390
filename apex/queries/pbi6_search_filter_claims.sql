-- Copied from db/queries/pbi6_search_filter_claims.sql by apex/build_install.ps1. Do not edit here.
-- Page sources: paste each query into its APEX region, LOV or process.
-- Not an install script: the binds (:P10_...) only work inside APEX pages.

-- =====================================================================
-- PBI #6: Search and Filter Claims
-- Page items, LOVs and region sources that let HR Benefits find claims
-- by employee, term and status, and follow up on approved claims that
-- are still awaiting payment.
-- No schema changes: everything reads the secure views from PBI #3/#4/#5
-- (claim_secure_v, payroll_claim_v), which only return rows to HR
-- Benefits for claims across the whole program.
--
-- Page numbers are placeholders: change them to match your app.
--   Page 30 - All Claims     (HR Benefits, PBI #5): now a search page.
--             Replaces PBI #5's "All Claims" source.
--   Page 31 - Claim Details  (HR Benefits, PBI #5): the full claim, opened
--             from any search result. Unchanged.
--
-- Authorization scheme on page 30 and its navigation entry: IS_HR_BENEFITS
-- (PBI #5). The queries also check the role, so the regions are empty for
-- anyone else even if the scheme is missed.
--
-- Acceptance criteria and where they are met:
--   1. Search by employee               P30_EMPLOYEE (name or SAP number)
--   2. Filter by term                   P30_TERM
--   3. Filter by status                 P30_STATUS (every status, Draft
--                                       through Paid and Declined)
--   4. Approved claims awaiting payment "Awaiting Payment" region on page 30
--   5. Results show employee, term,     Both regions: employee_name,
--      status and current amounts;      term_name, status, claimed_amount,
--      open any result for the full     approved_amount, paid_amount,
--      claim                            amount_outstanding; CLAIM_ID links
--                                       to page 31
-- =====================================================================


-- =====================================================================
-- 1. Page items (region "Search", above the results)
--
-- P30_EMPLOYEE  Text Field (or Search Field)
--               Label "Employee", placeholder "Name or SAP number".
--               Matches any part of the employee's name, or the SAP
--               employee number exactly. Case is ignored.
-- P30_TERM      Select List, LOV: section 2a.
--               Display Null Value: Yes, Null Display Value "- All terms -".
-- P30_STATUS    Select List, LOV: section 2b.
--               Display Null Value: Yes, Null Display Value "- All statuses -".
--
-- For all three:
--   Session State > Storage: Per Session (Persistent), so the filters
--   stay set when the reviewer opens a claim and comes back.
--   Session State Protection: Unrestricted (they are search inputs).
--
-- Buttons in the Search region:
--   SEARCH  Action: Submit Page (or Dynamic Action, below).
--   RESET   Action: Redirect to page 30, Clear Cache: 30
--           (clears P30_EMPLOYEE, P30_TERM, P30_STATUS).
--
-- Dynamic Action "Refresh results":
--   Event: Change, Items: P30_TERM, P30_STATUS
--   (and Key Release / Enter on P30_EMPLOYEE, or the SEARCH button click)
--   True Action: Refresh, Regions: "Claims" and "Awaiting Payment".
--
-- On both report regions set Page Items to Submit:
--   P30_EMPLOYEE,P30_TERM,P30_STATUS
-- =====================================================================


-- =====================================================================
-- 2. List of Values
-- Shared Components > List of Values > Create > From Scratch > Dynamic.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 2a. LOV_CLAIM_TERMS - every term that has a claim, newest first.
-- Read from claim_secure_v, so it lists only terms the user may see.
-- ---------------------------------------------------------------------
select v.term_name               as display_value,
       v.term_name               as return_value
  from claim_secure_v v
 group by v.term_name
 order by max(v.term_start_date) desc, v.term_name;

-- ---------------------------------------------------------------------
-- 2b. LOV_CLAIM_STATUSES - every claim status, in process order:
-- Draft, Submitted, Returned for Correction, Endorsed - HR Review,
-- Approved - Awaiting Payment, Paid, Declined.
-- ---------------------------------------------------------------------
select st.status_label           as display_value,
       st.status_code            as return_value
  from claim_status st
 order by st.sort_order;


-- =====================================================================
-- 3. Page 30: Claims (Interactive Report)
-- Replaces PBI #5's "All Claims" source.
-- Authorization: IS_HR_BENEFITS.
-- Page Items to Submit: P30_EMPLOYEE,P30_TERM,P30_STATUS
-- Link column: CLAIM_ID -> page 31, set P31_CLAIM_ID = #CLAIM_ID#.
--   (APEX adds the checksum page 31 requires; PBI #5's Before Header
--   check on page 31 still runs.)
-- No Data Found message: "No claims match your search."
-- Column formatting:
--   CLAIMED_AMOUNT, APPROVED_AMOUNT, PAID_AMOUNT, AMOUNT_OUTSTANDING
--     format mask FML999G999G990D00
--   SUBMITTED_AT, UPDATED_AT  format mask "DD-MON-YYYY"
--   STATUS_CODE, TERM_START_DATE: hidden (used for sorting and the
--     IR's own filters).
--
-- An empty filter matches everything, so with no filters set the page
-- lists every claim in the program, drafts included. Pick "Draft" in
-- P30_STATUS to see only drafts.
-- =====================================================================
select v.claim_id,
       e.sap_employee_no,
       v.employee_name,
       v.school_name,
       v.term_name,
       v.term_start_date,
       v.status_code,
       v.status_label                                      as status,
       v.next_action_label                                 as with_whom,
       v.course_count,
       v.total_cost                                        as claimed_amount,
       v.approved_amount,
       v.paid_amount,
       case
           when v.status_code in ('APPROVED', 'PAID')
           then nvl(v.approved_amount, 0) - nvl(v.paid_amount, 0)
       end                                                 as amount_outstanding,
       v.submitted_at,
       v.updated_at
  from claim_secure_v v
  join employee e on e.employee_id = v.employee_id
 where (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y'
   -- 1. Employee: part of the name, or the exact SAP number.
   and (   :P30_EMPLOYEE is null
        or upper(v.employee_name)   like '%' || upper(trim(:P30_EMPLOYEE)) || '%'
        or upper(e.sap_employee_no) =         upper(trim(:P30_EMPLOYEE)))
   -- 2. Term.
   and (:P30_TERM   is null or v.term_name   = :P30_TERM)
   -- 3. Status.
   and (:P30_STATUS is null or v.status_code = :P30_STATUS)
 order by v.term_start_date desc, v.employee_name, v.claim_id;


-- =====================================================================
-- 4. Page 30: Awaiting Payment (Interactive Report or Classic Report)
-- Approved claims that Payroll has not yet paid, oldest approval first,
-- so HR Benefits can follow up. Honors the employee and term filters;
-- the status filter is ignored here (these are always "Approved -
-- Awaiting Payment").
-- Authorization: IS_HR_BENEFITS.
-- Page Items to Submit: P30_EMPLOYEE,P30_TERM
-- Link column: CLAIM_ID -> page 31, set P31_CLAIM_ID = #CLAIM_ID#.
-- Highlight rows where OPEN_ISSUE_COUNT > 0 (a failed payment, PBI #4).
-- No Data Found message: "No approved claims are awaiting payment."
--
-- payroll_claim_v (PBI #4) gives days_awaiting and the open payment
-- issues; claim_secure_v gives the claimed amount. Both return rows to
-- HR Benefits only.
-- =====================================================================
select v.claim_id,
       p.sap_employee_no,
       v.employee_name,
       v.school_name,
       v.term_name,
       v.status_label                                      as status,
       v.total_cost                                        as claimed_amount,
       p.approved_amount,
       p.paid_amount,
       p.amount_outstanding,
       p.approved_at,
       p.days_awaiting,
       p.open_issue_count,
       p.latest_issue,
       p.pay_note
  from claim_secure_v  v
  join payroll_claim_v p on p.claim_id = v.claim_id
 where (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y'
   and v.status_code = 'APPROVED'
   and (   :P30_EMPLOYEE is null
        or upper(v.employee_name)   like '%' || upper(trim(:P30_EMPLOYEE)) || '%'
        or upper(p.sap_employee_no) =         upper(trim(:P30_EMPLOYEE)))
   and (:P30_TERM is null or v.term_name = :P30_TERM)
 order by p.days_awaiting desc nulls last, v.claim_id;


-- =====================================================================
-- 5. Page 30: Claims by status (optional Classic Report or Badge List)
-- A count and total per status for the current employee/term filters,
-- to show the program's workload at a glance. Each row can link to
-- page 30 with P30_STATUS = #STATUS_CODE# to filter to that status.
-- Page Items to Submit: P30_EMPLOYEE,P30_TERM
-- =====================================================================
select st.status_code,
       st.status_label                                     as status,
       count(v.claim_id)                                   as claims,
       nvl(sum(v.total_cost), 0)                           as claimed_amount,
       nvl(sum(v.approved_amount), 0)                      as approved_amount,
       nvl(sum(v.paid_amount), 0)                          as paid_amount
  from claim_status st
  left join (select v.*, e.sap_employee_no
               from claim_secure_v v
               join employee e on e.employee_id = v.employee_id
              where (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y'
                and (   :P30_EMPLOYEE is null
                     or upper(v.employee_name)   like '%' || upper(trim(:P30_EMPLOYEE)) || '%'
                     or upper(e.sap_employee_no) =         upper(trim(:P30_EMPLOYEE)))
                and (:P30_TERM is null or v.term_name = :P30_TERM)) v
         on v.status_code = st.status_code
 group by st.status_code, st.status_label, st.sort_order
 order by st.sort_order;


-- =====================================================================
-- 6. Smoke test (SQL Workshop > SQL Commands)
-- Needs db/data/01_ to 06_test_data*.sql. Read only.
-- Set c_app_id to your application's ID.
-- Binds are replaced with PL/SQL variables so the filters can be tried
-- without the page. Expected:
--   TBROOKS (HR Benefits)
--     no filters           - every claim in the program, drafts included
--     employee 'casey'     - only Casey Morgan's claims
--     employee 'E1001'     - only Jordan Reyes's claims
--     term 'Fall 2025'     - only Fall 2025 claims
--     status 'DRAFT'       - only drafts
--     awaiting payment     - only APPROVED claims, each with amounts
--   JREYES, MALVAREZ, SOKAFOR - 0 rows everywhere (not HR Benefits)
-- =====================================================================
/*
declare
    c_app_id  constant number := 100;   -- change to your app ID

    procedure search (
        p_label     in varchar2,
        p_employee  in varchar2 default null,
        p_term      in varchar2 default null,
        p_status    in varchar2 default null
    )
    is
        l_count  pls_integer := 0;
    begin
        dbms_output.put_line('-- ' || p_label);
        for r in (select v.claim_id, v.employee_name, v.term_name, v.status_label,
                         v.total_cost, v.approved_amount, v.paid_amount
                    from claim_secure_v v
                    join employee e on e.employee_id = v.employee_id
                   where (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y'
                     and (   p_employee is null
                          or upper(v.employee_name)   like '%' || upper(trim(p_employee)) || '%'
                          or upper(e.sap_employee_no) =         upper(trim(p_employee)))
                     and (p_term   is null or v.term_name   = p_term)
                     and (p_status is null or v.status_code = p_status)
                   order by v.term_start_date desc, v.employee_name, v.claim_id) loop
            l_count := l_count + 1;
            dbms_output.put_line('   #' || rpad(r.claim_id, 5) || rpad(r.employee_name, 16)
                                 || rpad(r.term_name, 13) || rpad(r.status_label, 30)
                                 || ' claimed=' || r.total_cost
                                 || ' approved=' || nvl(to_char(r.approved_amount), '-')
                                 || ' paid='     || nvl(to_char(r.paid_amount), '-'));
        end loop;
        dbms_output.put_line('   rows=' || l_count);
    end search;

    procedure awaiting_payment
    is
        l_count  pls_integer := 0;
    begin
        dbms_output.put_line('-- awaiting payment');
        for r in (select v.claim_id, v.employee_name, v.term_name, v.status_code,
                         p.approved_amount, p.amount_outstanding, p.days_awaiting
                    from claim_secure_v  v
                    join payroll_claim_v p on p.claim_id = v.claim_id
                   where (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y'
                     and v.status_code = 'APPROVED') loop
            l_count := l_count + 1;
            dbms_output.put_line('   #' || rpad(r.claim_id, 5) || rpad(r.employee_name, 16)
                                 || rpad(r.term_name, 13) || rpad(r.status_code, 10)
                                 || ' approved=' || r.approved_amount
                                 || ' outstanding=' || r.amount_outstanding
                                 || ' days=' || r.days_awaiting);
        end loop;
        dbms_output.put_line('   rows=' || l_count);
    end awaiting_payment;
begin
    apex_session.create_session(p_app_id => c_app_id, p_page_id => 1, p_username => 'TBROOKS');
    dbms_output.put_line('== TBROOKS');
    search('no filters');
    search('employee casey',   p_employee => 'casey');
    search('employee E1001',   p_employee => 'E1001');
    search('term Fall 2025',   p_term     => 'Fall 2025');
    search('status DRAFT',     p_status   => 'DRAFT');
    search('E1001, APPROVED',  p_employee => 'E1001', p_status => 'APPROVED');
    awaiting_payment;
    apex_session.delete_session;

    for u in (select column_value as username
                from table(apex_t_varchar2('JREYES', 'MALVAREZ', 'SOKAFOR'))) loop
        apex_session.create_session(p_app_id => c_app_id, p_page_id => 1, p_username => u.username);
        dbms_output.put_line('== ' || u.username || ' (expect 0 rows)');
        search('no filters');
        awaiting_payment;
        apex_session.delete_session;
    end loop;
end;
*/
