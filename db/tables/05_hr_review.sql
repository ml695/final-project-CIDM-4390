-- =====================================================================
-- PBI #3: Verify evidence and determine reimbursement
-- Changes to the schema for the HR Benefits review.
--
-- Run order (a fresh install runs every step; an existing one starts at 2):
--   1. db/tables/01_ to 04_ and db/packages/claims_access.* (PBI #1, #2, #5)
--   2. this script
--   3. db/packages/claims_api.pks, then claims_api.pkb (now uses the
--      columns and tables below, and claims_access)
--   4. db/tables/06_hr_review_views.sql
-- =====================================================================

-- ---------------------------------------------------------------------
-- Policy settings: limits and service days as editable values, so a
-- policy change doesn't need a code change.
-- ---------------------------------------------------------------------
create table policy_setting (
    setting_code   varchar2(30)    constraint policy_setting_pk primary key,
    setting_value  number          not null,
    description    varchar2(400)   not null
);

insert into policy_setting (setting_code, setting_value, description)
values ('TERM_LIMIT',   4000, 'Term Limit: the most paid back for one Academic Term, in dollars.');
insert into policy_setting (setting_code, setting_value, description)
values ('ANNUAL_LIMIT', 8000, 'Annual Limit: the most paid back for one Academic Year, in dollars.');
insert into policy_setting (setting_code, setting_value, description)
values ('SERVICE_DAYS',   90, 'Days of service an Eligible Employee needs on the day the term starts.');

-- ---------------------------------------------------------------------
-- Claim: HR Benefits' review and decision.
--   academic_year        - the school's Academic Year, e.g. 2025-2026. Null
--                          means the default from the term start date
--                          (claims_api.default_academic_year); HR sets it
--                          when the school's calendar differs.
--   eligibility_verified - HR's finding: Y eligible, N not, null not yet checked.
--   eligibility_note     - why not eligible (required when N).
--   decision_code        - APPROVED (in full), PARTIAL (reduced) or DENIED.
--   decision_note        - optional note to the employee with the decision.
--   hr_reviewer_id       - the HR Benefits reviewer who last worked the claim.
-- approved_amount (added in PBI #5) holds the total after the limits.
-- ---------------------------------------------------------------------
alter table claim add (
    academic_year         varchar2(9)
                          constraint claim_academic_year_ck
                          check (regexp_like(academic_year, '^[0-9]{4}-[0-9]{4}$')),
    eligibility_verified  char(1)
                          constraint claim_eligibility_ck check (eligibility_verified in ('Y', 'N')),
    eligibility_note      varchar2(4000),
    decision_code         varchar2(10)
                          constraint claim_decision_code_ck
                          check (decision_code in ('APPROVED', 'PARTIAL', 'DENIED')),
    decision_note         varchar2(4000),
    decided_at            timestamp,
    hr_reviewer_id        number
                          constraint claim_hr_reviewer_fk references employee (employee_id)
);

-- ---------------------------------------------------------------------
-- Claim course: HR Benefits' verification of each course.
--   payment_verified - proof of payment checked: Y, N, or null not yet.
--   final_grade      - as read from the grade report.
--   grade_passing    - set by claims_api from final_grade (Passing Grade:
--                      C or better, or Pass).
--   eligible_cost    - the Eligible Expense the reviewer accepts, at most
--                      cost_paid.
--   hr_note          - the reviewer's reason when payment isn't verified,
--                      the cost is reduced, or a flagged duplicate is kept.
--   approved_amount  - set by the decision, after Term and Annual Limits.
--   decision_reason  - shown to the employee when the amount is reduced
--                      or denied.
-- ---------------------------------------------------------------------
alter table claim_course add (
    payment_verified  char(1)
                      constraint claim_course_payment_ck check (payment_verified in ('Y', 'N')),
    final_grade       varchar2(10),
    grade_passing     char(1)
                      constraint claim_course_passing_ck check (grade_passing in ('Y', 'N')),
    eligible_cost     number(10, 2)
                      constraint claim_course_eligible_ck check (eligible_cost >= 0),
    hr_note           varchar2(4000),
    approved_amount   number(10, 2)
                      constraint claim_course_approved_ck check (approved_amount >= 0),
    decision_reason   varchar2(4000),
    verified_by_id    number
                      constraint claim_course_verified_by_fk references employee (employee_id),
    verified_at       timestamp
);

-- ---------------------------------------------------------------------
-- The courses as they were when HR Benefits returned the claim.
-- On resubmit claims_api compares them with the current courses: if a
-- course or its stated purpose changed, the manager reviews the claim
-- again before HR continues. Cleared on resubmit.
-- ---------------------------------------------------------------------
create table claim_return_snapshot (
    claim_id       number          not null
                                   constraint crs_claim_fk references claim (claim_id) on delete cascade,
    course_number  varchar2(30)    not null,
    course_title   varchar2(200)   not null,
    job_relation   varchar2(4000)
);

create index crs_claim_ix on claim_return_snapshot (claim_id);

-- ---------------------------------------------------------------------
-- Decision guard (PBI #5), extended for PBI #3.
-- Also counts as a decision: HR's eligibility finding and decision code.
-- Also not a decision: RETURNED -> ENDORSED (the employee resubmitting a
-- claim HR returned, when no course changed).
-- ---------------------------------------------------------------------
create or replace trigger claim_decision_guard_trg
    before update of status_code, approved_amount, decline_reason,
                     eligibility_verified, decision_code on claim
    for each row
declare
    l_me        employee.employee_id%type;
    l_decision  boolean;
begin
    l_decision :=
           nvl(:new.approved_amount, -1) <> nvl(:old.approved_amount, -1)
        or nvl(:new.decline_reason, chr(0)) <> nvl(:old.decline_reason, chr(0))
        or nvl(:new.eligibility_verified, chr(0)) <> nvl(:old.eligibility_verified, chr(0))
        or nvl(:new.decision_code, chr(0)) <> nvl(:old.decision_code, chr(0))
        or (    :new.status_code <> :old.status_code
            and not (:old.status_code in ('DRAFT', 'RETURNED') and :new.status_code = 'SUBMITTED')
            and not (:old.status_code = 'RETURNED'             and :new.status_code = 'ENDORSED')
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

-- The same guard for the course-level review: Payroll can't change a
-- course's verification or approved amount.
create or replace trigger claim_course_decision_guard_trg
    before update of payment_verified, final_grade, grade_passing, eligible_cost,
                     hr_note, approved_amount, decision_reason on claim_course
    for each row
begin
    if claims_access.has_role('PAYROLL')     = 'Y'
       and claims_access.has_role('HR_BENEFITS') = 'N' then
        raise_application_error(claims_access.e_access_denied,
            'Payroll cannot change review decisions.');
    end if;
end;
/

commit;
