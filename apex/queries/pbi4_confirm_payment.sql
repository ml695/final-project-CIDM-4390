-- Copied from db/queries/pbi4_confirm_payment.sql by apex/build_install.ps1. Do not edit here.
-- Page sources: paste each query into its APEX region, LOV or process.
-- Not an install script: the binds (:P10_...) only work inside APEX pages.

-- =====================================================================
-- PBI #4: Confirm payment and check claim history
-- Region sources and page processes for recording payments, plus the
-- changes to the employee's pages (pages 1 and 10 from PBI #1).
--
-- Page numbers are placeholders: change them to match your app.
--   Page 40 - Payments           (Payroll: awaiting payment, issues, paid)
--             Replaces PBI #5's read-only "Payments to Reconcile" sources.
--   Page 41 - Record Payment     (Payroll, modal dialog, one claim)
--
-- Authorization scheme on pages 40 and 41 and the "Payments" navigation
-- entry: IS_PAYROLL (PBI #5). HR Benefits passes IS_PAYROLL and can see
-- these pages, but claims_api only lets Payroll record payments.
-- Region sources read the secure views; changes go through claims_api,
-- which checks the claim is approved and awaiting payment first.
--
-- Acceptance criteria -> where they are met:
--   1. Payroll sees approved claims awaiting payment  -> page 40, Awaiting Payment
--   2. Payroll records amount, date and reference     -> page 41, Record Payment
--   3. A failed payment stays approved, issue recorded -> page 41, Payment Issue;
--                                                        page 40, Payment Issues
--   4. Employee sees the claim was approved (pending)  -> page 10, Payment; page 1
--   5. Employee sees amount, date and reference (paid) -> page 10, Payment; page 1
-- =====================================================================


-- =====================================================================
-- Page 40: Payments
-- =====================================================================

-- ---------------------------------------------------------------------
-- Page 40: Awaiting Payment (Interactive Report)
-- Approved claims Payroll still has to pay, oldest approval first.
-- Link column: claim_id -> page 41 (modal), set P41_CLAIM_ID.
-- Highlight rows where open_issue_count > 0 (e.g. an IR highlight rule)
-- so failed payments stand out, and rows where pay_note is not null.
-- Dynamic Action on the region: event "Dialog Closed" -> Refresh this
-- region and the Payment Issues and Paid regions.
-- No Data Found message: "No approved claims are awaiting payment."
-- ---------------------------------------------------------------------
select p.claim_id,
       p.sap_employee_no,
       p.employee_name,
       p.school_name,
       p.term_name,
       p.approved_amount,
       p.approved_at,
       p.days_awaiting,
       p.open_issue_count,
       p.latest_issue,
       p.pay_note
  from payroll_claim_v p
 where p.status_code = 'APPROVED'
 order by p.approved_at nulls first, p.claim_id;


-- ---------------------------------------------------------------------
-- Page 40: Payment Issues (Classic Report)
-- Open issues for follow-up. The claims are still approved and awaiting
-- payment, so they also show in Awaiting Payment.
-- Link column: claim_id -> page 41 (modal), set P41_CLAIM_ID.
-- No Data Found message: "No payment issues to follow up."
-- ---------------------------------------------------------------------
select i.issue_id,
       i.claim_id,
       i.sap_employee_no,
       i.employee_name,
       i.term_name,
       i.approved_amount,
       i.issue_note                                     as issue,
       i.reported_by,
       i.reported_at,
       trunc(sysdate) - trunc(cast(i.reported_at as date)) as days_open
  from payment_issue_v i
 where i.issue_status = 'Open'
 order by i.reported_at;


-- ---------------------------------------------------------------------
-- Page 40: Paid (Interactive Report)
-- Payments recorded, newest first, for reconciliation with payroll.
-- amount_outstanding is always 0 here; keep it as a reconciliation check.
-- ---------------------------------------------------------------------
select p.claim_id,
       p.sap_employee_no,
       p.employee_name,
       p.school_name,
       p.term_name,
       p.approved_amount,
       p.paid_amount,
       p.paid_on,
       p.payment_reference,
       p.payment_recorded_by,
       p.payment_recorded_at,
       p.amount_outstanding
  from payroll_claim_v p
 where p.status_code = 'PAID'
 order by p.paid_on desc, p.claim_id desc;


-- =====================================================================
-- Page 41: Record Payment (Modal Dialog)
-- Authorization: IS_PAYROLL.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Page 41: Deny access to a claim outside the user's role (PBI #5).
-- Process, Before Header, first in sequence. Payroll can only open an
-- approved or paid claim, and sees only its payment details.
-- Also set P41_CLAIM_ID Session State Protection = Checksum Required -
-- Session Level, and Page Access Protection = Arguments Must Have Checksum.
-- ---------------------------------------------------------------------
/*
begin
    claims_access.require_claim_access(p_claim_id => :P41_CLAIM_ID, p_as_role => 'PAYROLL');
end;
*/


-- ---------------------------------------------------------------------
-- Page 41: Claim (Form region, source type SQL Query, no DML).
-- Primary key P41_CLAIM_ID. P41_STATUS_CODE hidden; the rest display only.
-- Show the Record Payment and Payment Issue regions only when
--   :P41_STATUS_CODE = 'APPROVED'
-- A paid claim shows the payment details read only.
-- ---------------------------------------------------------------------
select p.claim_id,
       p.sap_employee_no,
       p.employee_name,
       p.school_name,
       p.term_name,
       p.status_code,
       p.status_label,
       p.approved_amount,
       p.approved_at,
       p.days_awaiting,
       p.pay_note,
       p.paid_amount,
       p.paid_on,
       p.payment_reference,
       p.payment_recorded_by,
       p.payment_recorded_at
  from payroll_claim_v p
 where p.claim_id = :P41_CLAIM_ID;


-- ---------------------------------------------------------------------
-- Page 41: Record Payment (Static Content region)
-- Record a payment only after the separate payroll process confirms it
-- was paid. Help text on the region:
--   "Enter the payment as payroll confirmed it. The amount must match the
--    approved amount; if it doesn't, record a payment issue instead."
-- Items:
--   P41_PAID_AMOUNT        Number Field, default: PL/SQL Expression below
--   P41_PAID_ON            Date Picker, default: today, maximum: today
--   P41_PAYMENT_REFERENCE  Text Field, max length 60,
--                          help "The payroll document number."
-- Button RECORD_PAYMENT, confirmation message:
--   "Mark this claim paid? The employee will see the amount, date and
--    reference."
-- ---------------------------------------------------------------------

-- P41_PAID_AMOUNT default (Type: SQL Query): starts at the approved amount.
select p.approved_amount
  from payroll_claim_v p
 where p.claim_id = :P41_CLAIM_ID;

-- Process "Record Payment" - When Button Pressed: RECORD_PAYMENT,
-- then process "Close Dialog".
-- Success message: "Payment recorded. The claim is now paid."
/*
begin
    claims_api.record_payment(
        p_claim_id          => :P41_CLAIM_ID,
        p_paid_amount       => :P41_PAID_AMOUNT,
        p_paid_on           => to_date(:P41_PAID_ON, :APP_NLS_DATE_FORMAT),
        p_payment_reference => :P41_PAYMENT_REFERENCE);
end;
*/


-- ---------------------------------------------------------------------
-- Page 41: Payment Issue (Static Content region)
-- Record a payment that failed. The claim stays approved and awaiting
-- payment, and the issue stays open until resolved or the claim is paid.
-- Item P41_ISSUE (Textarea), label "What went wrong",
--   e.g. "Direct deposit rejected: account closed."
-- Button REPORT_ISSUE ("Record payment issue").
-- ---------------------------------------------------------------------

-- Process "Record Payment Issue" - When Button Pressed: REPORT_ISSUE,
-- then process "Close Dialog".
-- Success message: "Payment issue recorded. The claim is still awaiting payment."
/*
begin
    claims_api.record_payment_issue(p_claim_id => :P41_CLAIM_ID, p_issue => :P41_ISSUE);
end;
*/

-- Resolve an open issue without paying, e.g. after the payment was sent
-- again. Recording the payment resolves open issues on its own.
-- Items:
--   P41_ISSUE_ID         Select List, LOV below; display null "- Choose an issue -"
--   P41_RESOLUTION_NOTE  Textarea, label "How it was resolved"
-- Button RESOLVE_ISSUE. Server-side condition: Rows returned (LOV query).

-- LOV: P41_ISSUE_ID (open issues on this claim)
select to_char(i.reported_at, 'Mon DD, YYYY') || ' - ' || substr(i.issue_note, 1, 80) as display_value,
       i.issue_id                                                                as return_value
  from payment_issue_v i
 where i.claim_id     = :P41_CLAIM_ID
   and i.issue_status = 'Open'
 order by i.reported_at;

-- Process "Resolve Payment Issue" - When Button Pressed: RESOLVE_ISSUE
-- Success message: "Payment issue resolved."
/*
begin
    claims_api.resolve_payment_issue(p_issue_id => :P41_ISSUE_ID, p_note => :P41_RESOLUTION_NOTE);
end;
*/


-- ---------------------------------------------------------------------
-- Page 41: Payment Issues (Classic Report): every issue on this claim,
-- open and resolved, for follow-up.
-- No Data Found message: "No payment issues recorded for this claim."
-- ---------------------------------------------------------------------
select i.issue_status                                   as status,
       i.issue_note                                     as issue,
       i.reported_by,
       i.reported_at,
       i.resolution_note                                as resolution,
       i.resolved_by,
       i.resolved_at
  from payment_issue_v i
 where i.claim_id = :P41_CLAIM_ID
 order by i.reported_at desc, i.issue_id desc;


-- =====================================================================
-- Changes to the employee's pages (pages 1 and 10, PBI #1)
-- Employees see approval and payment, never payment issues.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Page 1: My Claims (Interactive Report). Replaces PBI #5's source with
-- payment columns: while pending the status reads "Approved - Awaiting
-- Payment"; once paid it shows the amount, date and reference.
-- ---------------------------------------------------------------------
select v.claim_id,
       v.school_name,
       v.term_name,
       v.term_end_date,
       v.status_label                                   as status,
       v.course_count,
       v.total_cost,
       v.approved_amount,
       v.paid_amount,
       v.paid_on,
       v.payment_reference,
       case v.assignee_role
           when 'EMPLOYEE' then 'You'
           else v.next_action_label
       end                                              as next_action_by,
       v.submitted_at
  from claim_secure_v v
 where v.employee_id = (select claims_access.current_employee_id from dual)
 order by v.created_at desc;


-- ---------------------------------------------------------------------
-- Page 10: "Payment" (Static Content region with display-only items).
-- Server-side condition: :P10_STATUS_CODE in ('APPROVED', 'PAID')
-- Items P10_PAID_AMOUNT, P10_PAID_ON and P10_PAYMENT_REFERENCE:
--   server-side condition :P10_STATUS_CODE = 'PAID'.
-- ---------------------------------------------------------------------
select case v.status_code
           when 'APPROVED' then 'Approved - awaiting payment'
           when 'PAID'     then 'Paid'
       end                                              as payment_status,
       v.approved_amount,
       v.decided_at                                     as approved_on,
       v.paid_amount,
       v.paid_on,
       v.payment_reference,
       case v.status_code
           when 'APPROVED'
           then 'Your claim was approved for $'
                || trim(to_char(v.approved_amount, '999G999G990D00'))
                || '. Payroll will pay it through the regular payroll process. '
                || 'The amount, date and reference will show here once the payment is confirmed.'
           when 'PAID'
           then 'You were paid $' || trim(to_char(v.paid_amount, '999G999G990D00'))
                || ' on ' || to_char(v.paid_on, 'fmMonth DD, YYYY')
                || '. Payment reference: ' || v.payment_reference || '.'
       end                                              as payment_message
  from claim_secure_v v
 where v.claim_id    = :P10_CLAIM_ID
   and v.status_code in ('APPROVED', 'PAID')
   and v.employee_id = (select claims_access.current_employee_id from dual);


-- ---------------------------------------------------------------------
-- Page 10: Claim history (Classic Report): the employee's own claim, now
-- with the payment. Payment issues are Payroll's follow-up, so
-- PAYMENT_FAILED and PAYMENT_ISSUE_RESOLVED entries are left out.
-- (PBI #7 covers the full action history for authorized staff.)
-- ---------------------------------------------------------------------
select h.acted_at,
       case h.action_code
           when 'SUBMITTED'         then 'Submitted'
           when 'RESUBMITTED'       then 'Resubmitted'
           when 'RETURNED'          then 'Returned for correction'
           when 'ENDORSED'          then 'Endorsed by manager'
           when 'DECLINED'          then 'Declined'
           when 'DECIDED'           then 'Decided by HR Benefits'
           when 'PAYMENT_CONFIRMED' then 'Payment confirmed'
           else initcap(replace(h.action_code, '_', ' '))
       end                                              as action,
       a.first_name || ' ' || a.last_name               as by_whom,
       h.reason                                         as details
  from claim_action_history h
  join employee a on a.employee_id = h.actor_id
  join claim c    on c.claim_id    = h.claim_id
 where h.claim_id    = :P10_CLAIM_ID
   and c.employee_id = (select claims_access.current_employee_id from dual)
   and h.action_code not in ('PAYMENT_FAILED', 'PAYMENT_ISSUE_RESOLVED')
 order by h.acted_at, h.history_id;


-- =====================================================================
-- Smoke test (SQL Workshop > SQL Commands)
-- Needs db/data/05_test_data_payment.sql. Everything is rolled back.
-- Set c_app_id to your application's ID.
-- Expected:
--   1. SOKAFOR sees 2 claims awaiting payment (Jordan $1,180.00 and Casey
--      $640.00) and 1 open issue (Casey).
--   2. A wrong amount on Jordan's claim is rejected; it stays APPROVED.
--   3. A payment issue on Jordan's claim: still APPROVED, 1 open issue.
--   4. Jordan's payment recorded: PAID, issue resolved, history entry.
--   5. Reusing a payment reference on Casey's claim is rejected.
--   6. TBROOKS (HR Benefits), JREYES and MALVAREZ can't record payment.
--   7. JREYES sees $1,180.00, the pay date and reference PR-TEST-0001.
-- =====================================================================
/*
declare
    c_app_id  constant number := 100;   -- change to your app ID

    l_jordan  claim.claim_id%type;     -- Jordan, Spring 2026, approved
    l_casey   claim.claim_id%type;     -- Casey, Fall 2025, approved, open issue
    l_count   pls_integer;
    l_status  claim.status_code%type;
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

    function status_of (p_claim_id in number) return varchar2
    is
        l_s claim.status_code%type;
    begin
        select status_code into l_s from claim where claim_id = p_claim_id;
        return l_s;
    end status_of;

    function open_issues (p_claim_id in number) return pls_integer
    is
        l_n pls_integer;
    begin
        select count(*) into l_n from claim_payment_issue
         where claim_id = p_claim_id and resolved_at is null;
        return l_n;
    end open_issues;
begin
    select c.claim_id into l_jordan
      from claim c join employee e on e.employee_id = c.employee_id
     where e.sap_employee_no = 'E1001' and c.term_name = 'Spring 2026';

    select c.claim_id into l_casey
      from claim c join employee e on e.employee_id = c.employee_id
     where e.sap_employee_no = 'E1002' and c.term_name = 'Fall 2025';

    -- 1. Payroll's list of approved claims awaiting payment.
    sign_in('SOKAFOR');
    select count(*) into l_count from payroll_claim_v where status_code = 'APPROVED';
    dbms_output.put_line('Awaiting payment: ' || l_count || ' (expect 2)');
    select count(*) into l_count from payment_issue_v where issue_status = 'Open';
    dbms_output.put_line('Open issues: ' || l_count || ' (expect 1)');

    -- 2. Amount doesn't match the approved amount.
    begin
        claims_api.record_payment(l_jordan, 1000, trunc(sysdate), 'PR-TEST-0001');
        dbms_output.put_line('FAIL: wrong amount accepted');
    exception
        when others then
            dbms_output.put_line('OK: ' || sqlerrm);
    end;
    dbms_output.put_line('  status ' || status_of(l_jordan) || ' (expect APPROVED)');

    -- 3. The payment failed: issue recorded, claim stays approved.
    claims_api.record_payment_issue(l_jordan, 'Direct deposit returned: invalid routing number.');
    dbms_output.put_line('After issue: ' || status_of(l_jordan) || ', open issues '
                         || open_issues(l_jordan) || ' (expect APPROVED, 1)');

    -- 4. Paid on the next run: recorded, issue resolved.
    claims_api.record_payment(l_jordan, 1180, trunc(sysdate), 'PR-TEST-0001');
    dbms_output.put_line('After payment: ' || status_of(l_jordan) || ', open issues '
                         || open_issues(l_jordan) || ' (expect PAID, 0)');
    for r in (select action_code, reason from claim_action_history
               where claim_id = l_jordan order by acted_at, history_id) loop
        dbms_output.put_line('  ' || rpad(r.action_code, 24) || r.reason);
    end loop;

    -- 5. The same reference can't be used twice.
    begin
        claims_api.record_payment(l_casey, 640, trunc(sysdate), 'PR-TEST-0001');
        dbms_output.put_line('FAIL: duplicate reference accepted');
    exception
        when others then
            dbms_output.put_line('OK: ' || sqlerrm);
    end;

    -- 6. Only Payroll records payments.
    for u in (select column_value as username
                from table(apex_t_varchar2('TBROOKS', 'JREYES', 'MALVAREZ'))) loop
        sign_in(u.username);
        begin
            claims_api.record_payment(l_casey, 640, trunc(sysdate), 'PR-TEST-0002');
            dbms_output.put_line('FAIL: ' || u.username || ' recorded a payment');
        exception
            when others then
                dbms_output.put_line('OK: ' || u.username || ' - ' || sqlerrm);
        end;
    end loop;

    -- 7. The employee sees the payment.
    sign_in('JREYES');
    for r in (select status_label, paid_amount, paid_on, payment_reference
                from claim_secure_v where claim_id = l_jordan) loop
        dbms_output.put_line('Jordan sees: ' || r.status_label || ' ' || r.paid_amount
                             || ' on ' || to_char(r.paid_on, 'YYYY-MM-DD') || ' ref ' || r.payment_reference);
    end loop;
    select count(*) into l_count from payment_issue_v;
    dbms_output.put_line('Jordan sees payment issues: ' || l_count || ' (expect 0)');

    apex_session.delete_session;
    rollback;
end;
*/
