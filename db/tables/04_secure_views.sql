-- =====================================================================
-- PBI #5: Role-Based Access to Claims
-- Secure views and the decision guard. Access is enforced here, in the
-- data layer, and not only on the pages.
-- Run after 03_role_based_access.sql and db/packages/claims_access.*.
--
-- Pages read claims through these views, never from claim_summary_v or
-- the base tables directly:
--   claim_secure_v           - claims the user may see, all columns
--   claim_course_secure_v    - courses on those claims
--   claim_document_secure_v  - documents on those claims (with the file)
--   payroll_claim_v          - payment details only, for Payroll
-- (select ... from dual) around the package calls lets Oracle run them
-- once per query instead of once per row.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Claims the current user may see:
--   their own claims (Employee),
--   claims assigned to them for review (Manager),
--   every claim in the program (HR Benefits).
-- Payroll is not here: it gets payroll_claim_v, which leaves out courses,
-- stated purposes and documents.
-- ---------------------------------------------------------------------
create or replace view claim_secure_v as
select v.*,
       c.approved_amount,
       c.paid_amount,
       c.paid_on,
       c.payment_reference
  from claim_summary_v v
  join claim c on c.claim_id = v.claim_id
 where v.employee_id = (select claims_access.current_employee_id from dual)
    or (    v.assignee_role = 'MANAGER'
        and v.assignee_id   = (select claims_access.current_employee_id from dual))
    or (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y';

create or replace view claim_course_secure_v as
select cc.*
  from claim_course cc
 where cc.claim_id in (select claim_id from claim_secure_v);

-- Use this view, not CLAIM_DOCUMENT, as the table of a "Download BLOB"
-- column, so the download itself is checked too.
create or replace view claim_document_secure_v as
select d.*
  from claim_document d
 where d.claim_id in (select claim_id from claim_secure_v);

-- ---------------------------------------------------------------------
-- Payroll: only what is needed to reconcile and confirm payment.
-- Approved and paid claims; Payroll and HR Benefits only. Read only:
-- nothing here lets Payroll change a review decision.
-- ---------------------------------------------------------------------
create or replace view payroll_claim_v as
select c.claim_id,
       e.sap_employee_no,
       e.first_name || ' ' || e.last_name               as employee_name,
       s.school_name,
       c.term_name,
       c.status_code,
       st.status_label,
       c.approved_amount,
       case c.status_code
           when 'APPROVED' then 'Awaiting payment'
           when 'PAID'     then 'Paid'
       end                                                as payment_status,
       c.paid_amount,
       c.paid_on,
       c.payment_reference,
       nvl(c.approved_amount, 0) - nvl(c.paid_amount, 0) as amount_outstanding
  from claim c
  join employee e      on e.employee_id  = c.employee_id
  join school s        on s.school_id    = c.school_id
  join claim_status st on st.status_code = c.status_code
 where c.status_code in ('APPROVED', 'PAID')
   and (   (select claims_access.has_role('PAYROLL')     from dual) = 'Y'
        or (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y');

-- ---------------------------------------------------------------------
-- Decision guard: Payroll cannot change review decisions.
-- A review decision is a change to the approved amount or decline reason,
-- or any status change except the two that are not decisions:
--   DRAFT or RETURNED -> SUBMITTED  (the employee submitting their own claim)
--   APPROVED -> PAID                (Payroll confirming payment, PBI #4)
-- A Payroll user who is not also HR Benefits gets an error, unless they are
-- acting as the claim's assigned manager (a manager can work in Payroll).
-- ---------------------------------------------------------------------
create or replace trigger claim_decision_guard_trg
    before update of status_code, approved_amount, decline_reason on claim
    for each row
declare
    l_me        employee.employee_id%type;
    l_decision  boolean;
begin
    l_decision :=
           nvl(:new.approved_amount, -1) <> nvl(:old.approved_amount, -1)
        or nvl(:new.decline_reason, chr(0)) <> nvl(:old.decline_reason, chr(0))
        or (    :new.status_code <> :old.status_code
            and not (:old.status_code in ('DRAFT', 'RETURNED') and :new.status_code = 'SUBMITTED')
            and not (:old.status_code = 'APPROVED'             and :new.status_code = 'PAID'));

    if l_decision
       and claims_access.has_role('PAYROLL')     = 'Y'
       and claims_access.has_role('HR_BENEFITS') = 'N' then
        l_me := claims_access.current_employee_id;
        if not (:old.assignee_role = 'MANAGER' and :old.assignee_id = l_me) then
            raise_application_error(claims_access.e_access_denied,
                'Payroll cannot change review decisions.');
        end if;
    end if;
end;
/
