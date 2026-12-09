-- =====================================================================
-- PBI #3: Verify evidence and determine reimbursement
-- Views for the HR Benefits review and for the employee's view of the
-- decision. Run after 05_hr_review.sql and db/packages/claims_api.*.
--
-- The secure views from 04_secure_views.sql are recreated so they include
-- the new columns (a "select *" view keeps the column list it was created
-- with). Their access rules are unchanged.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Claims the current user may see (rules unchanged from PBI #5), now with
-- HR Benefits' review and decision.
-- academic_year is the effective one: HR's, or the default.
-- ---------------------------------------------------------------------
create or replace view claim_secure_v as
select v.*,
       c.approved_amount,
       c.paid_amount,
       c.paid_on,
       c.payment_reference,
       nvl(c.academic_year, claims_api.default_academic_year(c.term_start_date))
                                                          as academic_year,
       c.eligibility_verified,
       c.eligibility_note,
       c.decision_code,
       case c.decision_code
           when 'APPROVED' then 'Approved in full'
           when 'PARTIAL'  then 'Partly approved'
           when 'DENIED'   then 'Denied'
       end                                                as decision_label,
       c.decision_note,
       c.decided_at,
       c.hr_reviewer_id,
       case when h.employee_id is not null
            then h.first_name || ' ' || h.last_name
       end                                                as hr_reviewer_name
  from claim_summary_v v
  join claim c         on c.claim_id    = v.claim_id
  left join employee h on h.employee_id = c.hr_reviewer_id
 where v.employee_id = (select claims_access.current_employee_id from dual)
    or (    v.assignee_role = 'MANAGER'
        and v.assignee_id   = (select claims_access.current_employee_id from dual))
    or (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y';

-- Recreated so they pick up the new course columns. Same rules as PBI #5.
create or replace view claim_course_secure_v as
select cc.*
  from claim_course cc
 where cc.claim_id in (select claim_id from claim_secure_v);

create or replace view claim_document_secure_v as
select d.*
  from claim_document d
 where d.claim_id in (select claim_id from claim_secure_v);

-- ---------------------------------------------------------------------
-- HR Benefits: one row per course with the verification so far, the
-- duplicate flag, the evidence covering it, and the amount the decision
-- would record right now (after the limits). HR Benefits only.
-- ---------------------------------------------------------------------
create or replace view claim_course_review_v as
select cc.course_id,
       cc.claim_id,
       cc.course_number,
       cc.course_title,
       cc.job_relation,
       cc.cost_paid,
       cc.payment_verified,
       cc.final_grade,
       cc.grade_passing,
       cc.eligible_cost,
       cc.hr_note,
       cc.verified_at,
       case when vb.employee_id is not null
            then vb.first_name || ' ' || vb.last_name
       end                                                    as verified_by_name,
       claims_api.duplicate_of(cc.course_id)                  as duplicate_flag,
       (select listagg(d.file_name, ', ') within group (order by d.uploaded_at)
          from claim_document d
          join claim_document_course dc on dc.document_id = d.document_id
         where dc.course_id     = cc.course_id
           and d.doc_type_code  = 'RECEIPT')                  as receipts,
       (select listagg(d.file_name, ', ') within group (order by d.uploaded_at)
          from claim_document d
          join claim_document_course dc on dc.document_id = d.document_id
         where dc.course_id     = cc.course_id
           and d.doc_type_code  = 'GRADE_REPORT')             as grade_reports,
       -- Decided claims show what was recorded; open ones show a preview.
       case when c.decision_code is not null
            then cc.approved_amount
            else claims_api.course_approved_amount(cc.course_id)
       end                                                    as approved_amount,
       case when c.decision_code is not null
            then cc.decision_reason
            else claims_api.course_decision_reason(cc.course_id)
       end                                                    as decision_reason,
       case
           when cc.payment_verified is null                         then 'Not verified'
           when cc.payment_verified = 'N'                           then 'Payment not verified'
           when cc.final_grade is null                              then 'Grade missing'
           when cc.grade_passing = 'N'                              then 'Grade not passing'
           when cc.eligible_cost is null                            then 'Eligible cost missing'
           else 'Verified'
       end                                                    as verification_status
  from claim_course_secure_v cc
  join claim c          on c.claim_id     = cc.claim_id
  left join employee vb on vb.employee_id = cc.verified_by_id
 where (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y';
