-- Copied from db/queries/pbi2_manager_review.sql by apex/build_install.ps1. Do not edit here.
-- Page sources: paste each query into its APEX region, LOV or process.
-- Not an install script: the binds (:P10_...) only work inside APEX pages.

-- =====================================================================
-- PBI #2: Review the educational purpose
-- Region sources and page processes for the manager's review, plus the
-- changes to the employee's claim page (page 10 from PBI #1).
--
-- Page numbers are placeholders: change them to match your app.
--   Page 20 - Claims to Review (manager's queue)
--   Page 21 - Review Claim (courses, documents, endorse / return / decline)
--
-- A manager only sees a claim while it is Submitted and assigned to them.
-- claims_api checks the same thing before any action.
-- =====================================================================


-- ---------------------------------------------------------------------
-- Page 20: Claims to Review (Interactive Report)
-- Link column: claim_id -> page 21, set P21_CLAIM_ID.
-- ---------------------------------------------------------------------
select v.claim_id,
       v.employee_name,
       v.school_name,
       v.term_name,
       v.course_count,
       v.total_cost,
       v.submitted_at,
       case when exists (select 1
                           from claim_action_history h
                          where h.claim_id    = v.claim_id
                            and h.action_code = 'RESUBMITTED')
            then 'Yes' else 'No'
       end                                   as corrected
  from claim_summary_v v
 where v.status_code   = 'SUBMITTED'
   and v.assignee_role = 'MANAGER'
   and v.assignee_id   = (select claims_api.current_employee_id from dual)
 order by v.submitted_at;


-- ---------------------------------------------------------------------
-- Page 21: Claim header (Static Content region with display-only items,
-- or a Form region with source type SQL Query and no DML).
-- If this returns no row, the claim is not waiting for this manager:
-- add a "Before Header" branch back to page 20 when P21_EMPLOYEE_NAME is null.
-- ---------------------------------------------------------------------
select v.claim_id,
       v.employee_name,
       v.school_name,
       v.term_name,
       v.term_start_date,
       v.term_end_date,
       v.course_count,
       v.total_cost,
       v.submitted_at
  from claim_summary_v v
 where v.claim_id      = :P21_CLAIM_ID
   and v.status_code   = 'SUBMITTED'
   and v.assignee_role = 'MANAGER'
   and v.assignee_id   = (select claims_api.current_employee_id from dual);


-- ---------------------------------------------------------------------
-- Page 21: Courses and their connection to the employee's work
-- (Classic Report, or Cards with job_relation as the body).
-- ---------------------------------------------------------------------
select cc.course_number,
       cc.course_title,
       cc.cost_paid,
       cc.job_relation                       as connection_to_work
  from claim_course cc
  join claim c on c.claim_id = cc.claim_id
 where cc.claim_id     = :P21_CLAIM_ID
   and c.status_code   = 'SUBMITTED'
   and c.assignee_role = 'MANAGER'
   and c.assignee_id   = (select claims_api.current_employee_id from dual)
 order by cc.course_number;


-- ---------------------------------------------------------------------
-- Page 21: Supporting documents (Classic Report, read only).
-- FILE_SIZE column: type "Download BLOB", table CLAIM_DOCUMENT,
-- BLOB column FILE_CONTENT, primary key DOCUMENT_ID,
-- MIME type MIME_TYPE, filename FILE_NAME.
-- ---------------------------------------------------------------------
select d.document_id,
       dt.doc_type_label                     as document_type,
       d.file_name,
       dbms_lob.getlength(d.file_content)    as file_size,
       (select listagg(cc.course_number, ', ') within group (order by cc.course_number)
          from claim_document_course dc
          join claim_course cc on cc.course_id = dc.course_id
         where dc.document_id = d.document_id) as courses_covered
  from claim_document d
  join document_type dt on dt.doc_type_code = d.doc_type_code
  join claim c          on c.claim_id       = d.claim_id
 where d.claim_id      = :P21_CLAIM_ID
   and c.status_code   = 'SUBMITTED'
   and c.assignee_role = 'MANAGER'
   and c.assignee_id   = (select claims_api.current_employee_id from dual)
 order by dt.sort_order, d.uploaded_at;


-- ---------------------------------------------------------------------
-- Page 21: Earlier questions and answers (Classic Report).
-- Shows what the manager asked and how the employee answered, for a
-- claim that was returned and corrected.
-- No Data Found message: "No earlier questions on this claim."
-- ---------------------------------------------------------------------
select case h.action_code
           when 'RETURNED'    then 'Question'
           when 'RESUBMITTED' then 'Answer'
       end                                   as entry,
       a.first_name || ' ' || a.last_name    as written_by,
       h.reason                              as text,
       h.acted_at
  from claim_action_history h
  join employee a on a.employee_id = h.actor_id
  join claim c    on c.claim_id    = h.claim_id
 where h.claim_id      = :P21_CLAIM_ID
   and h.action_code  in ('RETURNED', 'RESUBMITTED')
   and c.status_code   = 'SUBMITTED'
   and c.assignee_role = 'MANAGER'
   and c.assignee_id   = (select claims_api.current_employee_id from dual)
 order by h.acted_at;


-- ---------------------------------------------------------------------
-- Page 21: Decision
-- Item P21_NOTE (Textarea), label "Comment, question or reason":
--   Endorse - optional comment for HR Benefits
--   Return  - the question the employee must answer (required)
--   Decline - the reason the employee will see (required)
-- Buttons ENDORSE, RETURN, DECLINE. Each has its own process below.
-- claims_api rejects a Return or Decline without text, and the error is
-- shown on the page. Give DECLINE a confirmation message ("Decline this
-- claim? It will close and the employee will see your reason.").
-- After processing: branch to page 20.
-- ---------------------------------------------------------------------

-- Process "Endorse" - When Button Pressed: ENDORSE
-- Success message: "Claim endorsed and sent to HR Benefits."
/*
begin
    claims_api.endorse_claim(p_claim_id => :P21_CLAIM_ID, p_comment => :P21_NOTE);
end;
*/

-- Process "Return" - When Button Pressed: RETURN
-- Success message: "Claim returned to the employee with your question."
/*
begin
    claims_api.return_claim(p_claim_id => :P21_CLAIM_ID, p_question => :P21_NOTE);
end;
*/

-- Process "Decline" - When Button Pressed: DECLINE
-- Success message: "Claim declined. The employee can see your reason."
/*
begin
    claims_api.decline_claim(p_claim_id => :P21_CLAIM_ID, p_reason => :P21_NOTE);
end;
*/


-- =====================================================================
-- Changes to the employee's claim page (page 10, PBI #1)
-- =====================================================================

-- ---------------------------------------------------------------------
-- Page 10: "Your manager has a question" (Static Content region)
-- Server-side condition: Item P10_STATUS_CODE = RETURNED.
-- Source query for display-only items, or a Classic Report:
-- ---------------------------------------------------------------------
select v.returned_by_name                    as asked_by,
       v.return_reason                       as question
  from claim_summary_v v
 where v.claim_id    = :P10_CLAIM_ID
   and v.status_code = 'RETURNED'
   and v.employee_id = (select claims_api.current_employee_id from dual);

-- Item P10_RESPONSE (Textarea), label "Your answer", in the same region.
-- Rename the SUBMIT button's label to "Resubmit" when status is RETURNED
-- (or add a second button RESUBMIT with that condition).

-- Replace PBI #1's "Submit Claim" process with this one. A returned claim
-- goes back to the same manager who returned it.
-- Success message: "Your claim was sent for review."
/*
begin
    claims_api.submit_claim(p_claim_id => :P10_CLAIM_ID, p_response => :P10_RESPONSE);
end;
*/


-- ---------------------------------------------------------------------
-- Page 10: "This claim was declined" (Static Content region)
-- Server-side condition: Item P10_STATUS_CODE = DECLINED.
-- ---------------------------------------------------------------------
select v.decline_reason                      as reason,
       v.closed_at                           as declined_on
  from claim_summary_v v
 where v.claim_id    = :P10_CLAIM_ID
   and v.status_code = 'DECLINED'
   and v.employee_id = (select claims_api.current_employee_id from dual);

-- Make the claim read-only once it is no longer a draft or returned:
-- set the courses grid, the document upload region and the SAVE / SUBMIT
-- buttons to show only when
--   nvl(:P10_STATUS_CODE, 'DRAFT') in ('DRAFT', 'RETURNED')
-- claims_api refuses changes to any other claim either way.
