-- Copied from db/queries/pbi5_role_based_access.sql by apex/build_install.ps1. Do not edit here.
-- Page sources: paste each query into its APEX region, LOV or process.
-- Not an install script: the binds (:P10_...) only work inside APEX pages.

-- =====================================================================
-- PBI #5: Role-Based Access to Claims
-- Authorization schemes, page access checks, and the region sources for
-- the HR Benefits and Payroll pages.
--
-- Page numbers are placeholders: change them to match your app.
--   Page 1  - My Claims                (Employee, PBI #1)
--   Page 10 - Claim                    (Employee, PBI #1)
--   Page 20 - Claims to Review         (Manager, PBI #2)
--   Page 21 - Review Claim             (Manager, PBI #2)
--   Page 30 - All Claims               (HR Benefits, new)
--   Page 31 - Claim Details            (HR Benefits, new, read only)
--   Page 40 - Payments to Reconcile    (Payroll, new, read only)
--
-- Three layers, so one mistake doesn't expose a claim:
--   1. Authorization schemes hide pages and menu entries from other roles.
--   2. A "Before Header" check on every claim page denies a claim outside
--      the user's access before any region renders.
--   3. Region sources read the secure views (db/tables/04_secure_views.sql),
--      which only return rows the user may see.
-- =====================================================================


-- =====================================================================
-- 1. Authorization schemes
-- Shared Components > Security > Authorization Schemes > Create.
-- Type: Exists SQL Query. Validate: Once per session.
-- Error message: "You are not authorized to view this page."
-- =====================================================================

-- IS_EMPLOYEE - the login is linked to an employee record.
-- Pages 1 and 10; navigation entry "My Claims".
select 1 from dual where claims_access.has_role('EMPLOYEE') = 'Y';

-- IS_MANAGER - the employee has direct reports.
-- Pages 20 and 21; navigation entry "Claims to Review".
select 1 from dual where claims_access.has_role('MANAGER') = 'Y';

-- IS_HR_BENEFITS - granted HR Benefits.
-- Pages 30 and 31; navigation entry "All Claims".
select 1 from dual where claims_access.has_role('HR_BENEFITS') = 'Y';

-- IS_PAYROLL - granted Payroll, or HR Benefits (who reconcile with Payroll).
-- Page 40; navigation entry "Payments to Reconcile".
select 1
  from dual
 where claims_access.has_role('PAYROLL')     = 'Y'
    or claims_access.has_role('HR_BENEFITS') = 'Y';

-- Set each page's Security > Authorization Scheme to the matching scheme,
-- and the same scheme on its Navigation Menu entry, so users don't see
-- links to pages they can't open.
-- Validate "Once per session" means a role change shows after next sign-in.


-- =====================================================================
-- 2. Deny access to a claim outside the user's role
-- On each claim page add a process:
--   Execution Point: Before Header, sequence before any other process.
-- If the claim is not one the user may open through that page's role,
-- APEX shows an error page with "You do not have access to this claim."
-- and no region renders, so none of the claim's details are shown.
-- The message is the same for a claim that doesn't exist, so changing the
-- ID in the URL doesn't reveal which claims exist.
--
-- Also, on P10_CLAIM_ID, P21_CLAIM_ID and P31_CLAIM_ID set
--   Security > Session State Protection = Checksum Required - Session Level
-- and on each page Page Access Protection = Arguments Must Have Checksum.
-- =====================================================================

-- Page 10 (Employee): only their own claims.
/*
begin
    claims_access.require_claim_access(p_claim_id => :P10_CLAIM_ID, p_as_role => 'EMPLOYEE');
end;
*/

-- Page 21 (Manager): only claims assigned to them for review.
/*
begin
    claims_access.require_claim_access(p_claim_id => :P21_CLAIM_ID, p_as_role => 'MANAGER');
end;
*/

-- Page 31 (HR Benefits): any claim in the program.
/*
begin
    claims_access.require_claim_access(p_claim_id => :P31_CLAIM_ID, p_as_role => 'HR_BENEFITS');
end;
*/

-- Pages 10 and 21: change each "Download BLOB" column's Table Name from
-- CLAIM_DOCUMENT to CLAIM_DOCUMENT_SECURE_V (primary key DOCUMENT_ID,
-- BLOB column FILE_CONTENT, MIME type MIME_TYPE, filename FILE_NAME).


-- =====================================================================
-- 3. Employee pages (PBI #1) read through the secure view
-- Same columns as before; the view adds the access check. The explicit
-- employee_id filter stays so a manager or HR user sees only their own
-- claims on "My Claims".
-- =====================================================================

-- Page 1: My Claims (Interactive Report). Replaces PBI #1's source.
select v.claim_id,
       v.school_name,
       v.term_name,
       v.term_end_date,
       v.status_label                                   as status,
       v.course_count,
       v.total_cost,
       v.approved_amount,
       case v.assignee_role
           when 'EMPLOYEE' then 'You'
           else v.next_action_label
       end                                              as next_action_by,
       v.submitted_at
  from claim_secure_v v
 where v.employee_id = (select claims_access.current_employee_id from dual)
 order by v.created_at desc;

-- Page 10: Documents (Classic Report). Replaces PBI #1's source.
-- Only documents attached to the employee's own claim.
select d.document_id,
       dt.doc_type_label                     as document_type,
       d.file_name,
       dbms_lob.getlength(d.file_content)    as file_size,
       d.uploaded_at,
       (select listagg(cc.course_number, ', ') within group (order by cc.course_number)
          from claim_document_course dc
          join claim_course cc on cc.course_id = dc.course_id
         where dc.document_id = d.document_id) as courses_covered
  from claim_document_secure_v d
  join document_type dt on dt.doc_type_code = d.doc_type_code
  join claim c          on c.claim_id       = d.claim_id
 where d.claim_id    = :P10_CLAIM_ID
   and c.employee_id = (select claims_access.current_employee_id from dual)
 order by dt.sort_order, d.uploaded_at;


-- =====================================================================
-- 4. HR Benefits: every claim in the program
-- =====================================================================

-- ---------------------------------------------------------------------
-- Page 30: All Claims (Interactive Report)
-- Authorization: IS_HR_BENEFITS.
-- Link column: claim_id -> page 31, set P31_CLAIM_ID.
-- Drafts are the employee's work in progress, so they're left out.
-- ---------------------------------------------------------------------
select v.claim_id,
       v.employee_name,
       v.school_name,
       v.term_name,
       v.status_label                        as status,
       v.next_action_label                   as with_whom,
       v.course_count,
       v.total_cost,
       v.approved_amount,
       v.paid_amount,
       v.submitted_at,
       v.updated_at
  from claim_secure_v v
 where v.status_code <> 'DRAFT'
   and (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y'
 order by v.submitted_at;


-- ---------------------------------------------------------------------
-- Page 31: Claim header (Static Content region with display-only items,
-- or a Form region with source type SQL Query and no DML).
-- Authorization: IS_HR_BENEFITS. Before Header check: section 2.
-- ---------------------------------------------------------------------
select v.claim_id,
       v.employee_name,
       v.school_name,
       v.term_name,
       v.term_start_date,
       v.term_end_date,
       v.status_label,
       v.next_action_label,
       v.course_count,
       v.total_cost,
       v.approved_amount,
       v.return_reason,
       v.decline_reason,
       v.paid_amount,
       v.paid_on,
       v.payment_reference,
       v.submitted_at,
       v.closed_at
  from claim_secure_v v
 where v.claim_id = :P31_CLAIM_ID
   and (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y';


-- Page 31: Courses (Classic Report).
select cc.course_number,
       cc.course_title,
       cc.cost_paid,
       cc.job_relation                       as connection_to_work
  from claim_course_secure_v cc
 where cc.claim_id = :P31_CLAIM_ID
   and (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y'
 order by cc.course_number;


-- Page 31: Supporting documents (Classic Report).
-- FILE_SIZE column: "Download BLOB" on CLAIM_DOCUMENT_SECURE_V.
select d.document_id,
       dt.doc_type_label                     as document_type,
       d.file_name,
       dbms_lob.getlength(d.file_content)    as file_size,
       d.uploaded_at,
       (select listagg(cc.course_number, ', ') within group (order by cc.course_number)
          from claim_document_course dc
          join claim_course cc on cc.course_id = dc.course_id
         where dc.document_id = d.document_id) as courses_covered
  from claim_document_secure_v d
  join document_type dt on dt.doc_type_code = d.doc_type_code
 where d.claim_id = :P31_CLAIM_ID
   and (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y'
 order by dt.sort_order, d.uploaded_at;


-- =====================================================================
-- 5. Payroll: payment details only
-- =====================================================================

-- ---------------------------------------------------------------------
-- Page 40: Payments to Reconcile (Interactive Report, read only)
-- Authorization: IS_PAYROLL.
-- No link to a claim page, and no buttons that change a claim: Payroll
-- sees the employee, approved amount and payment status, nothing about
-- courses, purposes or documents. PBI #4 adds the Record Payment action.
-- Default report filter: payment_status = 'Awaiting payment'.
-- ---------------------------------------------------------------------
select p.claim_id,
       p.sap_employee_no,
       p.employee_name,
       p.term_name,
       p.approved_amount,
       p.payment_status,
       p.paid_amount,
       p.paid_on,
       p.payment_reference,
       p.amount_outstanding
  from payroll_claim_v p
 order by case p.payment_status when 'Awaiting payment' then 0 else 1 end,
          p.claim_id;


-- =====================================================================
-- 6. Smoke test (SQL Workshop > SQL Commands)
-- Signs in as each test user from db/data/03_test_data_roles.sql and
-- prints what they can see. Set c_app_id to your application's ID.
-- Expected:
--   JREYES   - own claims only (2); payroll rows 0; Casey's claim denied
--   CMORGAN  - own claim only (1); Jordan's claims denied
--   MALVAREZ - only Casey's submitted claim (assigned to her); Jordan's draft denied
--   TBROOKS  - every claim; payroll rows 1 (HR reconciles too)
--   SOKAFOR  - claim_secure_v 0; payroll rows 1 (Jordan's approved claim);
--              Casey's submitted claim denied; changing a decision fails
-- =====================================================================
/*
declare
    c_app_id  constant number := 100;   -- change to your app ID

    l_casey   claim.claim_id%type;
    l_jordan  claim.claim_id%type;     -- Jordan's approved Spring 2026 claim

    procedure show (p_user in varchar2)
    is
        l_claims   pls_integer;
        l_docs     pls_integer;
        l_payroll  pls_integer;
    begin
        apex_session.create_session(p_app_id => c_app_id, p_page_id => 1, p_username => p_user);

        select count(*) into l_claims  from claim_secure_v;
        select count(*) into l_docs    from claim_document_secure_v;
        select count(*) into l_payroll from payroll_claim_v;

        dbms_output.put_line(rpad(p_user, 10)
            || ' claims=' || l_claims
            || ' docs='   || l_docs
            || ' payroll=' || l_payroll
            || ' casey_claim=' || claims_access.can_view_claim(l_casey)
            || ' jordan_approved=' || claims_access.can_view_claim(l_jordan));

        apex_session.delete_session;
    end show;
begin
    select c.claim_id into l_casey
      from claim c join employee e on e.employee_id = c.employee_id
     where e.sap_employee_no = 'E1002' and c.term_name = 'Spring 2026';

    select c.claim_id into l_jordan
      from claim c join employee e on e.employee_id = c.employee_id
     where e.sap_employee_no = 'E1001' and c.status_code = 'APPROVED';

    show('JREYES');
    show('CMORGAN');
    show('MALVAREZ');
    show('TBROOKS');
    show('SOKAFOR');

    -- Payroll cannot change a review decision.
    apex_session.create_session(p_app_id => c_app_id, p_page_id => 1, p_username => 'SOKAFOR');
    begin
        update claim set approved_amount = 9999 where claim_id = l_jordan;
        dbms_output.put_line('FAIL: Payroll changed the approved amount');
    exception
        when others then
            dbms_output.put_line('OK: ' || sqlerrm);
    end;
    rollback;
    apex_session.delete_session;
end;
*/
