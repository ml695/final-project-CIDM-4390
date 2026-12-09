-- Copied from db/queries/pbi1_submit_claim.sql by apex/build_install.ps1. Do not edit here.
-- Page sources: paste each query into its APEX region, LOV or process.
-- Not an install script: the binds (:P10_...) only work inside APEX pages.

-- =====================================================================
-- PBI #1: Submit a claim after the term
-- Region sources, LOVs and page processes for the APEX pages.
--
-- Page numbers are placeholders: change them to match your app.
--   Page 1  - My Claims (list)
--   Page 10 - Claim (header form, courses grid, documents, submit)
--
-- Every query filters on the current employee. Pages only call
-- claims_api for changes; they hold no business rules.
-- =====================================================================


-- ---------------------------------------------------------------------
-- Page 1: My Claims (Interactive Report)
-- Shows each claim's status and who needs to act next.
-- Link column: claim_id -> page 10, set P10_CLAIM_ID.
-- ---------------------------------------------------------------------
select v.claim_id,
       v.school_name,
       v.term_name,
       v.term_end_date,
       v.status_label                                   as status,
       v.course_count,
       v.total_cost,
       case v.assignee_role
           when 'EMPLOYEE' then 'You'
           else v.next_action_label               -- view column added in PBI #2
       end                                              as next_action_by,
       v.submitted_at
  from claim_summary_v v
 where v.employee_id = (select claims_api.current_employee_id from dual)
 order by v.created_at desc;


-- ---------------------------------------------------------------------
-- Page 10: Claim header
-- Form region, source type SQL Query. Primary key item: P10_CLAIM_ID.
-- Turn off the region's built-in DML; the processes below save it.
-- ---------------------------------------------------------------------
select v.claim_id,
       v.school_id,
       v.term_name,
       v.term_start_date,
       v.term_end_date,
       v.status_code,
       v.status_label,
       v.total_cost,
       case v.assignee_role
           when 'EMPLOYEE' then 'You'
           else v.next_action_label               -- view column added in PBI #2
       end                                              as next_action_by
  from claim_summary_v v
 where v.claim_id    = :P10_CLAIM_ID
   and v.employee_id = (select claims_api.current_employee_id from dual);

-- LOV: P10_SCHOOL_ID
select school_name as display_value,
       school_id   as return_value
  from school
 order by school_name;

-- Process "Save Draft" (PL/SQL Code), on SAVE and SUBMIT buttons, runs first.
-- Creates the claim the first time, updates it after that.
/*
begin
    if :P10_CLAIM_ID is null then
        :P10_CLAIM_ID := claims_api.create_claim(
            p_school_id       => :P10_SCHOOL_ID,
            p_term_name       => :P10_TERM_NAME,
            p_term_start_date => to_date(:P10_TERM_START_DATE, :APP_NLS_DATE_FORMAT),
            p_term_end_date   => to_date(:P10_TERM_END_DATE,   :APP_NLS_DATE_FORMAT));
    else
        claims_api.update_claim(
            p_claim_id        => :P10_CLAIM_ID,
            p_school_id       => :P10_SCHOOL_ID,
            p_term_name       => :P10_TERM_NAME,
            p_term_start_date => to_date(:P10_TERM_START_DATE, :APP_NLS_DATE_FORMAT),
            p_term_end_date   => to_date(:P10_TERM_END_DATE,   :APP_NLS_DATE_FORMAT));
    end if;
end;
*/
-- Server-side condition: Item P10_STATUS_CODE is null, DRAFT or RETURNED
-- (PL/SQL Expression: nvl(:P10_STATUS_CODE, 'DRAFT') in ('DRAFT', 'RETURNED')).
-- Branch after processing back to page 10 with P10_CLAIM_ID set, so a new
-- draft can be reopened later.


-- ---------------------------------------------------------------------
-- Page 10: Courses (Interactive Grid, editable)
-- Primary key column: COURSE_ID. Display when P10_CLAIM_ID is not null.
-- Save: replace the grid's DML with the PL/SQL process below.
-- ---------------------------------------------------------------------
select cc.course_id,
       cc.course_number,
       cc.course_title,
       cc.cost_paid,
       cc.job_relation,
       (select listagg(dt.doc_type_label, ', ') within group (order by dt.sort_order)
          from document_type dt
         where exists (select 1
                         from claim_document d
                         join claim_document_course dc on dc.document_id = d.document_id
                        where d.claim_id      = cc.claim_id
                          and d.doc_type_code = dt.doc_type_code
                          and dc.course_id    = cc.course_id)) as documents_attached
  from claim_course cc
  join claim c on c.claim_id = cc.claim_id
 where cc.claim_id   = :P10_CLAIM_ID
   and c.employee_id = (select claims_api.current_employee_id from dual)
 order by cc.course_number;

-- Grid process "Save Courses" (Interactive Grid - Automatic Row Processing,
-- Target Type: PL/SQL Code). DOCUMENTS_ATTACHED is query only.
/*
begin
    case :APEX$ROW_STATUS
        when 'C' then
            :COURSE_ID := claims_api.add_course(
                p_claim_id      => :P10_CLAIM_ID,
                p_course_number => :COURSE_NUMBER,
                p_course_title  => :COURSE_TITLE,
                p_cost_paid     => :COST_PAID,
                p_job_relation  => :JOB_RELATION);
        when 'U' then
            claims_api.update_course(
                p_course_id     => :COURSE_ID,
                p_course_number => :COURSE_NUMBER,
                p_course_title  => :COURSE_TITLE,
                p_cost_paid     => :COST_PAID,
                p_job_relation  => :JOB_RELATION);
        when 'D' then
            claims_api.remove_course(p_course_id => :COURSE_ID);
    end case;
end;
*/


-- ---------------------------------------------------------------------
-- Page 10: Documents (Classic Report)
-- One row per uploaded document and the courses it covers.
-- FILE_SIZE column: type "Download BLOB", table CLAIM_DOCUMENT,
-- BLOB column FILE_CONTENT, primary key DOCUMENT_ID,
-- MIME type MIME_TYPE, filename FILE_NAME.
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
  from claim_document d
  join document_type dt on dt.doc_type_code = d.doc_type_code
  join claim c          on c.claim_id       = d.claim_id
 where d.claim_id    = :P10_CLAIM_ID
   and c.employee_id = (select claims_api.current_employee_id from dual)
 order by dt.sort_order, d.uploaded_at;

-- LOV: P10_DOC_TYPE (Select List)
select doc_type_label
       || case is_required when 'Y' then ' (required)' end as display_value,
       doc_type_code                                         as return_value
  from document_type
 order by sort_order;

-- LOV: P10_DOC_COURSES (Checkbox Group or Shuttle - one document can cover many courses)
select course_number || ' - ' || course_title as display_value,
       course_id                               as return_value
  from claim_course
 where claim_id = :P10_CLAIM_ID
 order by course_number;

-- Process "Upload Document" on the UPLOAD button.
-- P10_FILE: File Browse item, Storage Type = Table APEX_APPLICATION_TEMP_FILES,
-- Purge File at = End of Request.
/*
declare
    l_file        apex_application_temp_files%rowtype;
    l_document_id claim_document.document_id%type;
begin
    select *
      into l_file
      from apex_application_temp_files
     where name = :P10_FILE;

    l_document_id := claims_api.add_document(
        p_claim_id      => :P10_CLAIM_ID,
        p_doc_type_code => :P10_DOC_TYPE,
        p_file_name     => l_file.filename,
        p_mime_type     => l_file.mime_type,
        p_file_content  => l_file.blob_content,
        p_course_ids    => apex_string.split_numbers(:P10_DOC_COURSES, ':'));
end;
*/

-- Process "Remove Document": a link column on the report sets
-- P10_REMOVE_DOCUMENT_ID and submits the page with request REMOVE_DOCUMENT.
/*
begin
    claims_api.remove_document(p_document_id => :P10_REMOVE_DOCUMENT_ID);
end;
*/


-- ---------------------------------------------------------------------
-- Page 10: "Before you submit" checklist (Classic Report)
-- Lists what is still missing. Empty when the claim can be submitted.
-- No Data Found message: "Ready to submit."
-- ---------------------------------------------------------------------
select column_value as still_needed
  from table(claims_api.submit_problems(:P10_CLAIM_ID));

-- SUBMIT button server-side condition (Rows returned = none):
select 1
  from table(claims_api.submit_problems(:P10_CLAIM_ID));

-- Process "Submit Claim" on the SUBMIT button, after "Save Draft".
-- If anything is missing, claims_api raises an error, APEX shows it, and the
-- claim stays a draft.
/*
begin
    claims_api.submit_claim(p_claim_id => :P10_CLAIM_ID);
end;
*/
-- Success message: "Your claim was sent to your manager for review."


-- ---------------------------------------------------------------------
-- Check: claims waiting for the signed-in manager (used by PBI #2).
-- Confirms a submitted claim reached the employee's direct manager.
-- ---------------------------------------------------------------------
select v.claim_id,
       v.employee_name,
       v.school_name,
       v.term_name,
       v.total_cost,
       v.submitted_at
  from claim_summary_v v
 where v.assignee_role = 'MANAGER'
   and v.assignee_id   = (select claims_api.current_employee_id from dual)
 order by v.submitted_at;
