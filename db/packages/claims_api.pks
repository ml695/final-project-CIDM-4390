-- =====================================================================
-- Claims API: the only place business rules live (see spec).
-- APEX pages call these operations and hold no business logic.
-- PBI #1 operations: drafts, courses, documents, submit.
-- PBI #2 operations: manager endorse, return and decline; resubmit.
-- PBI #3 operations: HR Benefits verification, limits, return, decision.
-- PBI #4 operations: Payroll records payments and payment issues.
-- =====================================================================
create or replace package claims_api as

    -- Error codes the pages can show or test for.
    e_not_found      constant pls_integer := -20001;  -- claim/course/document missing or not yours
    e_no_employee    constant pls_integer := -20002;  -- login not linked to an employee
    e_invalid        constant pls_integer := -20003;  -- bad or missing input
    e_not_editable   constant pls_integer := -20004;  -- claim is not a draft or returned
    e_cannot_submit  constant pls_integer := -20005;  -- submit_problems is not empty
    -- -20006 is claims_access.e_access_denied.
    e_cannot_decide  constant pls_integer := -20007;  -- decision_problems is not empty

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
    -- Exception: a claim HR Benefits returned goes to the manager who
    -- endorsed it first if the employee changed a course or its stated
    -- purpose (PBI #3).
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

    -- HR Benefits review (PBI #3) -----------------------------------------
    -- Only an HR Benefits reviewer can act, only while the claim is
    -- Endorsed (waiting for HR), and never on their own claim.
    -- Anyone else gets e_not_found.
    --
    -- The functions below change nothing and can be used in SQL, so the
    -- pages show the same amounts the decision will record.

    -- A value from policy_setting: TERM_LIMIT, ANNUAL_LIMIT, SERVICE_DAYS.
    function policy_value (p_setting_code in varchar2) return number;

    -- 'Y' if the grade is a Passing Grade (C or better, or Pass), 'N' if
    -- not, null if there is no grade.
    function is_passing_grade (p_grade in varchar2) return varchar2;

    -- The Academic Year a term belongs to when the school's calendar isn't
    -- known: a term starting July or later is in that year's 2025-2026 year.
    function default_academic_year (p_term_start_date in date) return varchar2;

    -- The claim's Academic Year: the one HR set, or the default.
    function academic_year_of (p_claim_id in claim.claim_id%type) return varchar2;

    -- What the employee record says against eligibility on the term start
    -- date (not active, not full-time, too few days of service), or null if
    -- nothing. A help for the reviewer, who records the finding.
    function eligibility_findings (p_claim_id in claim.claim_id%type) return varchar2;

    -- Duplicate expense flag: the employee's other claims at the same school
    -- (not drafts, not declined) that include the same course number.
    -- Null if there are none.
    function duplicate_of (p_course_id in claim_course.course_id%type) return varchar2;

    -- What's left of the Term Limit and Annual Limit for this claim, after
    -- the employee's other approved and paid claims at the same school.
    function term_limit_remaining   (p_claim_id in claim.claim_id%type) return number;
    function annual_limit_remaining (p_claim_id in claim.claim_id%type) return number;

    -- The course's amount after the limits are applied, with the reason
    -- when it is less than the cost paid. Courses use up the remaining
    -- limit in course number order. Before the decision these are a
    -- preview; the decision stores them on the course.
    function course_approved_amount (p_course_id in claim_course.course_id%type) return number;
    function course_decision_reason (p_course_id in claim_course.course_id%type) return varchar2;
    function claim_approved_total   (p_claim_id  in claim.claim_id%type)         return number;

    -- Everything that stops HR from deciding the claim, one message per
    -- problem. Empty means it can be decided.
    function decision_problems (p_claim_id in claim.claim_id%type) return apex_t_varchar2;

    -- Sets the claim's Academic Year (format 2025-2026). Null goes back to
    -- the default.
    procedure hr_set_academic_year (
        p_claim_id       in claim.claim_id%type,
        p_academic_year  in claim.academic_year%type
    );

    -- Records whether the employee is eligible (Y or N). A note is
    -- required when N; the employee sees it.
    procedure hr_verify_eligibility (
        p_claim_id     in claim.claim_id%type,
        p_is_eligible  in varchar2,
        p_note         in varchar2 default null
    );

    -- Records the checks for one course: proof of payment (Y or N), the
    -- final grade from the grade report, and the eligible cost. A note is
    -- required when payment isn't verified, the eligible cost is less than
    -- the cost paid, or a flagged duplicate is kept. Any value can be left
    -- null to finish later.
    procedure hr_verify_course (
        p_course_id         in claim_course.course_id%type,
        p_payment_verified  in varchar2,
        p_final_grade       in varchar2,
        p_eligible_cost     in number,
        p_note              in varchar2 default null
    );

    -- Sends the claim back to the employee, saying what is missing (for
    -- example an unreadable receipt). On resubmit it comes back to HR, or
    -- to the manager first if the employee changed a course or its purpose.
    procedure hr_return_claim (
        p_claim_id  in claim.claim_id%type,
        p_missing   in varchar2
    );

    -- Applies the limits, stores each course's approved amount and reason,
    -- and records the decision:
    --   some amount approved -> Approved - Awaiting Payment (to Payroll)
    --   nothing approved     -> Declined (closed)
    -- p_note is optional and shown to the employee.
    -- Raises e_cannot_decide, and changes nothing, if decision_problems
    -- is not empty.
    procedure hr_decide_claim (
        p_claim_id  in claim.claim_id%type,
        p_note      in varchar2 default null
    );

    -- Payroll (PBI #4) ----------------------------------------------------
    -- Only a Payroll user can act, only while the claim is Approved -
    -- Awaiting Payment, and never on their own claim. Anyone else gets
    -- e_not_found. Payroll never changes a review decision.

    -- Records a payment confirmed by the separate payroll process: the
    -- amount, the pay date and the payroll reference. The amount must
    -- match the approved amount; if it doesn't, record a payment issue
    -- instead. The claim moves to Paid and closes, open payment issues are
    -- resolved, and the employee sees the amount, date and reference.
    procedure record_payment (
        p_claim_id           in claim.claim_id%type,
        p_paid_amount        in claim.paid_amount%type,
        p_paid_on            in claim.paid_on%type,
        p_payment_reference  in claim.payment_reference%type
    );

    -- Records that a payment failed (required description). The claim
    -- stays Approved - Awaiting Payment and the issue stays open for
    -- follow-up.
    procedure record_payment_issue (
        p_claim_id  in claim.claim_id%type,
        p_issue     in varchar2
    );

    -- Closes an open payment issue without paying the claim, e.g. once the
    -- payment has been sent again. The note (required) says what was done.
    procedure resolve_payment_issue (
        p_issue_id  in claim_payment_issue.issue_id%type,
        p_note      in varchar2
    );

end claims_api;
/
