create or replace package body claims_access as

    function current_username return varchar2
    is
    begin
        return upper(coalesce(sys_context('APEX$SESSION', 'APP_USER'), user));
    end current_username;

    function current_employee_id return employee.employee_id%type
    is
        l_employee_id employee.employee_id%type;
    begin
        select employee_id
          into l_employee_id
          from employee
         where apex_username = current_username;
        return l_employee_id;
    exception
        when no_data_found then
            return null;
    end current_employee_id;

    function has_role (p_role_code in varchar2) return varchar2
    is
        l_employee_id  employee.employee_id%type := current_employee_id;
        l_found        pls_integer;
    begin
        if l_employee_id is null then
            return 'N';
        end if;

        case upper(p_role_code)
            when c_employee then
                return 'Y';
            when c_manager then
                select count(*)
                  into l_found
                  from dual
                 where exists (select 1 from employee where manager_id = l_employee_id);
            else
                select count(*)
                  into l_found
                  from dual
                 where exists (select 1
                                 from employee_role
                                where employee_id = l_employee_id
                                  and role_code   = upper(p_role_code));
        end case;

        return case when l_found > 0 then 'Y' else 'N' end;
    end has_role;

    function can_view_claim (
        p_claim_id  in claim.claim_id%type,
        p_as_role   in varchar2 default null
    ) return varchar2
    is
        l_me        employee.employee_id%type := current_employee_id;
        l_role      varchar2(30)              := upper(p_as_role);
        l_owner     claim.employee_id%type;
        l_assignee  claim.assignee_id%type;
        l_asg_role  claim.assignee_role%type;
        l_status    claim.status_code%type;
    begin
        if l_me is null or p_claim_id is null then
            return 'N';
        end if;

        select employee_id, assignee_id, assignee_role, status_code
          into l_owner, l_assignee, l_asg_role, l_status
          from claim
         where claim_id = p_claim_id;

        if (l_role is null or l_role = c_employee)
           and l_owner = l_me then
            return 'Y';
        end if;

        if (l_role is null or l_role = c_manager)
           and l_asg_role = c_manager
           and l_assignee = l_me then
            return 'Y';
        end if;

        if (l_role is null or l_role = c_hr_benefits)
           and has_role(c_hr_benefits) = 'Y' then
            return 'Y';
        end if;

        if (l_role is null or l_role = c_payroll)
           and l_status in ('APPROVED', 'PAID')
           and has_role(c_payroll) = 'Y' then
            return 'Y';
        end if;

        return 'N';
    exception
        when no_data_found then
            return 'N';
    end can_view_claim;

    procedure require_claim_access (
        p_claim_id  in claim.claim_id%type,
        p_as_role   in varchar2 default null
    )
    is
    begin
        if p_claim_id is not null
           and can_view_claim(p_claim_id, p_as_role) = 'N' then
            raise_application_error(e_access_denied, 'You do not have access to this claim.');
        end if;
    end require_claim_access;

end claims_access;
/
