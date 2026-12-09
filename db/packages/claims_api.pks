-- =====================================================================
-- Claims API: the only place business rules live (see spec).
-- APEX pages call these operations and hold no business logic.
-- PBI #1 operations: drafts, courses, documents, submit.
-- PBI #2 operations: manager endorse, return and decline; resubmit.
-- =====================================================================
create or replace package claims_api as

    -- Error codes the pages can show or test for.
    e_not_found      constant pls_integer := -20001;  -- claim/course/document missing or not yours
    e_no_employee    constant pls_integer := -20002;  -- login not linked to an employee
    e_invalid        constant pls_integer := -20003;  -- bad or missing input
    e_not_editable   constant pls_integer := -20004;  -- claim is not a draft or returned
    e_cannot_submit  constant pls_integer := -20005;  -- submit_problems is not empty

    -- The employee linked to the current APEX login.
    function current_employee_id return employee.employee_id%type;

    -- Drafts ------------------------------------------------------------
    function create_claim (
        p_school_id        in claim.school_id%type,
        p_term_name        in claim.term_name%type,
        p_term_start_date  in claim.term_start_date%type,
        p_term_end_date    in claim.term_end_date%type
    ) return claim.claim_id%type;

    procedure update_claim (
        p_claim_id         in claim.claim_id%type,
        p_school_id        in claim.school_id%type,
        p_term_name        in claim.term_name%type,
        p_term_start_date  in claim.term_start_date%type,
        p_term_end_date    in claim.term_end_date%type
    );

    -- Courses -----------------------------------------------------------
    function add_course (
        p_claim_id       in claim_course.claim_id%type,
        p_course_number  in claim_course.course_number%type,
        p_course_title   in claim_course.course_title%type,
        p_cost_paid      in claim_course.cost_paid%type,
        p_job_relation   in claim_course.job_relation%type default null
    ) return claim_course.course_id%type;

    procedure update_course (
        p_course_id      in claim_course.course_id%type,
        p_course_number  in claim_course.course_number%type,
        p_course_title   in claim_course.course_title%type,
        p_cost_paid      in claim_course.cost_paid%type,
        p_job_relation   in claim_course.job_relation%type default null
    );

    procedure remove_course (p_course_id in claim_course.course_id%type);

    -- Documents ---------------------------------------------------------
    -- p_course_ids: the courses this document covers. From an APEX shuttle
    -- or checkbox item pass apex_string.split_numbers(:P10_ITEM, ':').
    function add_document (
        p_claim_id       in claim_document.claim_id%type,
        p_doc_type_code  in claim_document.doc_type_code%type,
        p_file_name      in claim_document.file_name%type,
        p_mime_type      in claim_document.mime_type%type,
        p_file_content   in claim_document.file_content%type,
        p_course_ids     in apex_t_number default null
    ) return claim_document.document_id%type;

    procedure set_document_courses (
        p_document_id  in claim_document.document_id%type,
        p_course_ids   in apex_t_number
    );

    procedure remove_document (p_document_id in claim_document.document_id%type);

    -- Submit ------------------------------------------------------------
    -- Everything that stops the claim from being submitted, one message per
    -- problem. Empty means it can be submitted. Null claim id: empty list.
    function submit_problems (p_claim_id in claim.claim_id%type) return apex_t_varchar2;

    -- Sends a complete draft to the employee's direct manager.
    -- A returned claim goes back to the person who returned it; p_response is
    -- the employee's answer to their question and is kept in the history.
    -- Raises e_cannot_submit, and the claim is not sent, if anything is missing.
    procedure submit_claim (
        p_claim_id  in claim.claim_id%type,
        p_response  in varchar2 default null
    );

    -- Manager review (PBI #2) ---------------------------------------------
    -- Only the manager the claim is assigned to can act, and only while it
    -- is Submitted. Anyone else gets e_not_found.

    -- Sends the claim on to HR Benefits. p_comment is optional.
    procedure endorse_claim (
        p_claim_id  in claim.claim_id%type,
        p_comment   in varchar2 default null
    );

    -- Sends the claim back to the employee with a question (required).
    procedure return_claim (
        p_claim_id  in claim.claim_id%type,
        p_question  in varchar2
    );

    -- Closes the claim. The reason (required) is shown to the employee.
    procedure decline_claim (
        p_claim_id  in claim.claim_id%type,
        p_reason    in varchar2
    );

end claims_api;
/
