-- Copied from db/queries/pbi3_hr_review.sql by apex/build_install.ps1. Do not edit here.
-- Page sources: paste each query into its APEX region, LOV or process.
-- Not an install script: the binds (:P10_...) only work inside APEX pages.

-- =====================================================================
-- PBI #3: Verify evidence and determine reimbursement
-- Region sources and page processes for the HR Benefits review, plus the
-- changes to the employee's claim page (page 10 from PBI #1).
--
-- Page numbers are placeholders: change them to match your app.
--   Page 32 - Claims to Verify  (HR Benefits queue)
--   Page 33 - Verify Claim      (eligibility, courses, limits, decision)
--   Page 34 - Verify Course     (modal dialog, one course)
--
-- Authorization scheme on all three pages and the "Claims to Verify"
-- navigation entry: IS_HR_BENEFITS (PBI #5).
-- Region sources read the secure views; changes go through claims_api,
-- which checks the claim is waiting for HR before any action.
-- =====================================================================


-- ---------------------------------------------------------------------
-- Page 32: Claims to Verify (Interactive Report)
-- Endorsed claims waiting for HR Benefits, oldest first.
-- Link column: claim_id -> page 33, set P33_CLAIM_ID.
-- ---------------------------------------------------------------------
select v.claim_id,
       v.employee_name,
       v.school_name,
       v.term_name,
       v.academic_year,
       v.course_count,
       v.total_cost,
       (select max(h.acted_at)
          from claim_action_history h
         where h.claim_id = v.claim_id
           and h.to_status = 'ENDORSED')                as waiting_since,
       case when exists (select 1
                           from claim_action_history h
                          where h.claim_id    = v.claim_id
                            and h.action_code = 'RESUBMITTED'
                            and h.to_status   = 'ENDORSED')
            then 'Yes' else 'No'
       end                                              as corrected,
       (select count(*)
          from claim_course_review_v r
         where r.claim_id = v.claim_id
           and r.duplicate_flag is not null)            as possible_duplicates
  from claim_secure_v v
 where v.status_code = 'ENDORSED'
   and (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y'
 order by waiting_since;


-- =====================================================================
-- Page 33: Verify Claim
-- =====================================================================

-- ---------------------------------------------------------------------
-- Page 33: Deny access to a claim outside the user's role (PBI #5).
-- Process, Before Header, first in sequence.
-- ---------------------------------------------------------------------
/*
begin
    claims_access.require_claim_access(p_claim_id => :P33_CLAIM_ID, p_as_role => 'HR_BENEFITS');
end;
*/


-- ---------------------------------------------------------------------
-- Page 33: Claim header (Form region, source type SQL Query, no DML).
-- Items: P33_CLAIM_ID (primary key), P33_STATUS_CODE (hidden) and the
-- rest display only, except P33_ACADEMIC_YEAR (text field, see below).
-- Show the eligibility, courses-edit and decision regions only when
--   :P33_STATUS_CODE = 'ENDORSED'
-- A decided claim shows the same regions read only.
-- ---------------------------------------------------------------------
select v.claim_id,
       v.employee_name,
       v.school_name,
       v.term_name,
       v.term_start_date,
       v.term_end_date,
       v.academic_year,
       v.status_code,
       v.status_label,
       v.next_action_label,
       v.course_count,
       v.total_cost,
       v.approved_amount,
       v.decision_label,
       v.decision_note,
       v.decided_at,
       v.hr_reviewer_name,
       v.submitted_at
  from claim_secure_v v
 where v.claim_id = :P33_CLAIM_ID
   and (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y';


-- ---------------------------------------------------------------------
-- Page 33: Employee eligibility (Static Content region)
-- What the employee record says, for the reviewer to confirm.
-- Display-only items from this query:
-- ---------------------------------------------------------------------
select e.sap_employee_no,
       case e.is_active    when 'Y' then 'Yes' else 'No' end           as active,
       case e.is_full_time when 'Y' then 'Yes' else 'No' end           as full_time,
       e.hire_date,
       e.hire_date + claims_api.policy_value('SERVICE_DAYS')           as service_requirement_met_on,
       nvl(claims_api.eligibility_findings(c.claim_id),
           'Meets the eligibility rules on the term start date.')       as system_check,
       c.eligibility_verified,
       c.eligibility_note
  from claim_secure_v c
  join employee e on e.employee_id = c.employee_id
 where c.claim_id = :P33_CLAIM_ID
   and (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y';

-- Items:
--   P33_IS_ELIGIBLE      Radio Group, static values Eligible;Y,Not eligible;N
--                        (source: ELIGIBILITY_VERIFIED from the query above)
--   P33_ELIGIBILITY_NOTE Textarea, "Reason (shown to the employee)"
-- Button SAVE_ELIGIBILITY.
-- Process "Verify Eligibility" - When Button Pressed: SAVE_ELIGIBILITY
-- Success message: "Eligibility recorded."
/*
begin
    claims_api.hr_verify_eligibility(
        p_claim_id    => :P33_CLAIM_ID,
        p_is_eligible => :P33_IS_ELIGIBLE,
        p_note        => :P33_ELIGIBILITY_NOTE);
end;
*/


-- ---------------------------------------------------------------------
-- Page 33: Limits (Static Content region with display-only items).
-- Term and annual limits for this claim's employee and school, after
-- their other approved and paid claims.
-- P33_ACADEMIC_YEAR (text field, help text "The school's academic year,
-- e.g. 2025-2026. Clear it to use the default.") with button SAVE_YEAR.
-- ---------------------------------------------------------------------
select claims_api.policy_value('TERM_LIMIT')                    as term_limit,
       claims_api.term_limit_remaining(c.claim_id)              as term_limit_remaining,
       claims_api.policy_value('ANNUAL_LIMIT')                  as annual_limit,
       c.academic_year,
       claims_api.annual_limit_remaining(c.claim_id)            as annual_limit_remaining,
       c.total_cost                                             as requested,
       claims_api.claim_approved_total(c.claim_id)              as approved_if_decided_now
  from claim_secure_v c
 where c.claim_id = :P33_CLAIM_ID
   and (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y';

-- Process "Set Academic Year" - When Button Pressed: SAVE_YEAR
-- Success message: "Academic year saved. The limits were recalculated."
/*
begin
    claims_api.hr_set_academic_year(p_claim_id => :P33_CLAIM_ID, p_academic_year => :P33_ACADEMIC_YEAR);
end;
*/

-- Other claims that count against this claim's limits (Classic Report).
-- No Data Found message: "No other approved or paid claims at this school."
select o.claim_id,
       o.term_name,
       o.academic_year,
       o.status_label                                   as status,
       o.approved_amount,
       case when o.term_start_date = c.term_start_date
            then 'Term and annual' else 'Annual'
       end                                              as counts_against
  from claim_secure_v c
  join claim_secure_v o on o.employee_id = c.employee_id
                       and o.school_id   = c.school_id
                       and o.claim_id   <> c.claim_id
 where c.claim_id = :P33_CLAIM_ID
   and o.status_code in ('APPROVED', 'PAID')
   and (o.academic_year = c.academic_year or o.term_start_date = c.term_start_date)
   and (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y'
 order by o.term_start_date;


-- ---------------------------------------------------------------------
-- Page 33: Courses (Classic Report, or Interactive Report).
-- Link column: course_id -> page 34 (modal), set P34_COURSE_ID; show the
-- link only when :P33_STATUS_CODE = 'ENDORSED'.
-- Highlight rows where duplicate_flag is not null (e.g. Template Options
-- or a CSS class on the row) so possible duplicates stand out.
-- Dynamic Action on the region: event "Dialog Closed" -> Refresh this
-- region, the Limits region and the Decision region.
-- ---------------------------------------------------------------------
select r.course_id,
       r.course_number,
       r.course_title,
       r.job_relation                                   as connection_to_work,
       r.cost_paid,
       case r.payment_verified
           when 'Y' then 'Verified'
           when 'N' then 'Not verified'
       end                                              as proof_of_payment,
       r.final_grade,
       case r.grade_passing
           when 'Y' then 'Passing'
           when 'N' then 'Not passing'
       end                                              as grade_result,
       r.eligible_cost,
       r.duplicate_flag,
       r.receipts,
       r.grade_reports,
       r.approved_amount,
       r.decision_reason,
       r.verification_status,
       r.verified_by_name,
       r.verified_at
  from claim_course_review_v r
 where r.claim_id = :P33_CLAIM_ID
 order by r.course_number;


-- ---------------------------------------------------------------------
-- Page 33: Supporting documents (Classic Report).
-- FILE_SIZE column: "Download BLOB" on CLAIM_DOCUMENT_SECURE_V
-- (primary key DOCUMENT_ID, BLOB column FILE_CONTENT, MIME type
-- MIME_TYPE, filename FILE_NAME).
-- ---------------------------------------------------------------------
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
 where d.claim_id = :P33_CLAIM_ID
   and (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y'
 order by dt.sort_order, d.uploaded_at;


-- ---------------------------------------------------------------------
-- Page 33: Claim history (Classic Report): the manager's endorsement and
-- earlier questions and answers.
-- ---------------------------------------------------------------------
select h.acted_at,
       h.action_code                          as action,
       a.first_name || ' ' || a.last_name     as by_whom,
       h.reason                               as comment_or_reason
  from claim_action_history h
  join employee a on a.employee_id = h.actor_id
 where h.claim_id = :P33_CLAIM_ID
   and h.claim_id in (select claim_id from claim_secure_v)
   and (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y'
 order by h.acted_at, h.history_id;


-- ---------------------------------------------------------------------
-- Page 33: Decision
-- "Before you decide" (Classic Report): what is still missing.
-- No Data Found message: "Everything is verified. The claim can be decided."
-- Server-side condition: :P33_STATUS_CODE = 'ENDORSED'.
-- ---------------------------------------------------------------------
select column_value as still_to_do
  from table(claims_api.decision_problems(:P33_CLAIM_ID));

-- Item P33_NOTE (Textarea), label "Note to the employee":
--   Decide - optional note shown with the decision
--   Return - what is missing or needs correcting (required)
-- Buttons DECIDE ("Record decision") and RETURN ("Return to employee").
-- Server-side condition on both: :P33_STATUS_CODE = 'ENDORSED'.
-- Give DECIDE a confirmation message:
--   "Record the decision? The approved amount goes to Payroll and the
--    employee will see the amount and reasons for each course."
-- After processing: branch to page 32.

-- Process "Decide" - When Button Pressed: DECIDE
-- Success message: "Decision recorded."
/*
begin
    claims_api.hr_decide_claim(p_claim_id => :P33_CLAIM_ID, p_note => :P33_NOTE);
end;
*/

-- Process "Return" - When Button Pressed: RETURN
-- Success message: "Claim returned to the employee."
/*
begin
    claims_api.hr_return_claim(p_claim_id => :P33_CLAIM_ID, p_missing => :P33_NOTE);
end;
*/


-- =====================================================================
-- Page 34: Verify Course (Modal Dialog)
-- Authorization: IS_HR_BENEFITS.
-- =====================================================================

-- Before Header access check: the course's claim must be one HR can open.
-- An unknown course id gets the same "no access" error as any other claim.
/*
declare
    l_claim_id claim.claim_id%type;
begin
    select max(claim_id) into l_claim_id from claim_course where course_id = :P34_COURSE_ID;
    if l_claim_id is null then
        raise_application_error(claims_access.e_access_denied, 'You do not have access to this claim.');
    end if;
    claims_access.require_claim_access(p_claim_id => l_claim_id, p_as_role => 'HR_BENEFITS');
end;
*/

-- ---------------------------------------------------------------------
-- Form region, source type SQL Query, no DML. Primary key P34_COURSE_ID.
-- Display only: course number and title, connection to work, cost paid,
--   receipts, grade reports, duplicate flag (hide when null).
-- Editable:
--   P34_PAYMENT_VERIFIED  Radio Group: Verified;Y, Not verified;N
--   P34_FINAL_GRADE       Text Field, help "As shown on the grade report,
--                         e.g. A, B+, C, Pass. C or better, or Pass, is
--                         a passing grade."
--   P34_ELIGIBLE_COST     Number Field, help "Tuition and required fees
--                         you accept, up to the cost paid."
--   P34_HR_NOTE           Textarea, "Reason (shown to the employee)"
-- ---------------------------------------------------------------------
select r.course_id,
       r.claim_id,
       r.course_number,
       r.course_title,
       r.job_relation,
       r.cost_paid,
       r.receipts,
       r.grade_reports,
       r.duplicate_flag,
       r.payment_verified,
       r.final_grade,
       nvl(r.eligible_cost, r.cost_paid)    as eligible_cost,   -- starts at the cost paid
       r.hr_note
  from claim_course_review_v r
 where r.course_id = :P34_COURSE_ID;

-- Button SAVE. Process "Verify Course" - When Button Pressed: SAVE,
-- then process "Close Dialog".
/*
begin
    claims_api.hr_verify_course(
        p_course_id        => :P34_COURSE_ID,
        p_payment_verified => :P34_PAYMENT_VERIFIED,
        p_final_grade      => :P34_FINAL_GRADE,
        p_eligible_cost    => :P34_ELIGIBLE_COST,
        p_note             => :P34_HR_NOTE);
end;
*/


-- =====================================================================
-- Changes to the employee's claim page (page 10, PBI #1)
-- =====================================================================

-- ---------------------------------------------------------------------
-- Page 10: "Your claim was returned" (Static Content region).
-- Replaces PBI #2's "Your manager has a question" region: a claim can now
-- be returned by the manager or by HR Benefits.
-- Server-side condition: Item P10_STATUS_CODE = RETURNED.
-- ---------------------------------------------------------------------
select v.returned_by_name || ' ('
       || case v.returned_by_role
              when 'MANAGER'     then 'Manager'
              when 'HR_BENEFITS' then 'HR Benefits'
          end || ')'                                    as returned_by,
       v.return_reason                                  as what_is_needed,
       case v.returned_by_role
           when 'HR_BENEFITS'
           then 'When you resubmit, your claim goes back to HR Benefits. If you change a course '
                || 'or how it relates to your work, your manager reviews it again first.'
           else 'When you resubmit, your claim goes back to the same manager.'
       end                                              as what_happens_next
  from claim_secure_v v
 where v.claim_id    = :P10_CLAIM_ID
   and v.status_code = 'RETURNED'
   and v.employee_id = (select claims_access.current_employee_id from dual);


-- ---------------------------------------------------------------------
-- Page 10: "Decision" (Static Content region with display-only items).
-- Server-side condition: Rows returned (the query below), or
--   :P10_STATUS_CODE in ('APPROVED', 'PAID', 'DECLINED')
-- A claim the manager declined has no HR decision; PBI #2's "This claim
-- was declined" region still shows its reason.
-- ---------------------------------------------------------------------
select v.decision_label                                 as decision,
       v.total_cost                                     as requested,
       v.approved_amount,
       v.decision_note                                  as note_from_hr,
       v.decline_reason,
       v.decided_at
  from claim_secure_v v
 where v.claim_id    = :P10_CLAIM_ID
   and v.decision_code is not null
   and v.employee_id = (select claims_access.current_employee_id from dual);


-- ---------------------------------------------------------------------
-- Page 10: "Amount by course" (Classic Report), in the Decision region.
-- The reason shows for every course that was reduced or denied.
-- Same server-side condition as the Decision region.
-- ---------------------------------------------------------------------
select cc.course_number,
       cc.course_title,
       cc.cost_paid                                     as you_paid,
       cc.approved_amount                               as approved,
       case
           when cc.approved_amount = 0              then 'Denied'
           when cc.approved_amount < cc.cost_paid   then 'Reduced'
           else 'Approved'
       end                                              as result,
       cc.decision_reason                               as reason
  from claim_course_secure_v cc
  join claim c on c.claim_id = cc.claim_id
 where cc.claim_id = :P10_CLAIM_ID
   and c.decision_code is not null
   and c.employee_id = (select claims_access.current_employee_id from dual)
 order by cc.course_number;


-- =====================================================================
-- Smoke test (SQL Workshop > SQL Commands)
-- Needs db/data/04_test_data_hr_review.sql. Everything is rolled back.
-- Set c_app_id to your application's ID.
-- Expected:
--   1. Jordan's Summer 2026 claim (annual limit $2,920.00 left):
--        BCIS 4330  2,100.00
--        FINA 3320    820.00  reduced by $780.00, annual limit
--        MGMT 3330      0.00  duplicate of Spring 2026, eligible cost 0
--      Partly approved, $2,920.00, status APPROVED.
--   2. Casey's claim returned by HR, resubmitted without changes -> ENDORSED.
--   3. Payroll (SOKAFOR), the employee (CMORGAN) and the manager
--      (MALVAREZ) can't verify a course on it.
--   4. Returned again, purpose changed, resubmitted -> SUBMITTED to Maria.
-- =====================================================================
/*
declare
    c_app_id  constant number := 100;   -- change to your app ID

    l_jordan  claim.claim_id%type;     -- Jordan, Summer 2026, endorsed
    l_casey   claim.claim_id%type;     -- Casey, Spring 2026, submitted to Maria
    l_status  claim.status_code%type;
    l_who     varchar2(200);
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

    function course_id (p_claim_id in number, p_course_number in varchar2) return number
    is
        l_id number;
    begin
        select course_id into l_id from claim_course
         where claim_id = p_claim_id and course_number = p_course_number;
        return l_id;
    end course_id;
begin
    select c.claim_id into l_jordan
      from claim c join employee e on e.employee_id = c.employee_id
     where e.sap_employee_no = 'E1001' and c.term_name = 'Summer 2026';

    select c.claim_id into l_casey
      from claim c join employee e on e.employee_id = c.employee_id
     where e.sap_employee_no = 'E1002' and c.term_name = 'Spring 2026';

    -- 1. HR verifies and decides Jordan's claim.
    sign_in('TBROOKS');
    dbms_output.put_line('Term left '   || claims_api.term_limit_remaining(l_jordan)
                      || ', annual left ' || claims_api.annual_limit_remaining(l_jordan)
                      || ' (' || claims_api.academic_year_of(l_jordan) || ')');
    dbms_output.put_line('MGMT 3330: ' || claims_api.duplicate_of(course_id(l_jordan, 'MGMT 3330')));

    claims_api.hr_verify_eligibility(l_jordan, 'Y');
    claims_api.hr_verify_course(course_id(l_jordan, 'BCIS 4330'), 'Y', 'A', 2100);
    claims_api.hr_verify_course(course_id(l_jordan, 'FINA 3320'), 'Y', 'B', 1600);
    claims_api.hr_verify_course(course_id(l_jordan, 'MGMT 3330'), 'Y', 'A', 0,
        'Already reimbursed on your Spring 2026 claim.');
    claims_api.hr_decide_claim(l_jordan);

    for r in (select course_number, approved_amount, decision_reason
                from claim_course where claim_id = l_jordan order by course_number) loop
        dbms_output.put_line('  ' || rpad(r.course_number, 10) || to_char(r.approved_amount, '99990.00')
                             || '  ' || r.decision_reason);
    end loop;
    for r in (select status_code, decision_code, approved_amount from claim where claim_id = l_jordan) loop
        dbms_output.put_line('  ' || r.status_code || ' ' || r.decision_code || ' ' || r.approved_amount);
    end loop;

    -- 2. Maria endorses Casey's claim, HR returns it, Casey resubmits
    --    without changing a course: back to HR.
    sign_in('MALVAREZ');
    claims_api.endorse_claim(l_casey);
    sign_in('TBROOKS');
    claims_api.hr_return_claim(l_casey, 'The receipt is unreadable. Upload a clearer copy.');
    sign_in('CMORGAN');
    claims_api.submit_claim(l_casey, 'Uploaded a clearer scan.');
    select status_code into l_status from claim where claim_id = l_casey;
    dbms_output.put_line('Resubmitted, no course change: ' || l_status || ' (expect ENDORSED)');

    -- 3. Only HR Benefits can verify, even while the claim waits for HR.
    for u in (select column_value as username
                from table(apex_t_varchar2('SOKAFOR', 'CMORGAN', 'MALVAREZ'))) loop
        sign_in(u.username);
        begin
            claims_api.hr_verify_course(course_id(l_casey, 'BUSI 1301'), 'Y', 'A', 640);
            dbms_output.put_line('FAIL: ' || u.username || ' verified a course');
        exception
            when others then
                dbms_output.put_line('OK: ' || u.username || ' - ' || sqlerrm);
        end;
    end loop;

    -- 4. Returned again; Casey changes a stated purpose: to Maria first.
    sign_in('TBROOKS');
    claims_api.hr_return_claim(l_casey, 'ARTS 1316 does not match the receipt.');
    sign_in('CMORGAN');
    claims_api.update_course(course_id(l_casey, 'ARTS 1316'), 'ARTS 1316', 'Drawing I', 585.00,
        'Technical drawing for the plant layout diagrams I prepare.');
    claims_api.submit_claim(l_casey, 'Explained the course and fixed the receipt.');
    select c.status_code, e.first_name || ' ' || e.last_name
      into l_status, l_who
      from claim c left join employee e on e.employee_id = c.assignee_id
     where c.claim_id = l_casey;
    dbms_output.put_line('Resubmitted, purpose changed: ' || l_status || ' to ' || l_who
                         || ' (expect SUBMITTED to Maria Alvarez)');

    apex_session.delete_session;
    rollback;
end;
*/
