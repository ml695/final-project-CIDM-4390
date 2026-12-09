-- =====================================================================
-- Claims Access: who may see which claim (PBI #5).
-- Used by the secure views, APEX authorization schemes and page checks.
-- Every function answers for the current APEX login.
-- Y/N functions return varchar2 so they can be used in SQL.
-- =====================================================================
create or replace package claims_access as

    -- Raised when a user opens a claim outside their role's access.
    -- The message is the same whether or not the claim exists.
    e_access_denied  constant pls_integer := -20006;

    -- Role codes.
    c_employee     constant varchar2(30) := 'EMPLOYEE';
    c_manager      constant varchar2(30) := 'MANAGER';
    c_hr_benefits  constant varchar2(30) := 'HR_BENEFITS';
    c_payroll      constant varchar2(30) := 'PAYROLL';

    -- The APEX login (upper case), or the database user outside APEX.
    function current_username return varchar2;

    -- The employee linked to the current login, or null if there is none.
    -- Unlike claims_api.current_employee_id this never raises, so it is
    -- safe in views and authorization schemes.
    function current_employee_id return employee.employee_id%type;

    -- 'Y' if the current login holds the role:
    --   EMPLOYEE    - linked to an employee record
    --   MANAGER     - has at least one direct report
    --   HR_BENEFITS - granted in employee_role
    --   PAYROLL     - granted in employee_role
    function has_role (p_role_code in varchar2) return varchar2;

    -- 'Y' if the current login may open the claim.
    -- p_as_role null: through any role it holds. Otherwise only through that
    -- role, so each page can insist on the role it was built for:
    --   EMPLOYEE    - the claim is their own
    --   MANAGER     - the claim is assigned to them for review
    --   HR_BENEFITS - any claim in the program
    --   PAYROLL     - an approved or paid claim (payment details only)
    -- An unknown claim id returns 'N'.
    function can_view_claim (
        p_claim_id  in claim.claim_id%type,
        p_as_role   in varchar2 default null
    ) return varchar2;

    -- Raises e_access_denied unless can_view_claim is 'Y'.
    -- A null claim id (a new claim) passes.
    procedure require_claim_access (
        p_claim_id  in claim.claim_id%type,
        p_as_role   in varchar2 default null
    );

end claims_access;
/
