create or replace package body claims_api as

    -- -----------------------------------------------------------------
    -- Private types
    -- -----------------------------------------------------------------

    -- A course's reimbursement (PBI #3), keyed by course_id:
    --   allowed  - what the course qualifies for before the limits
    --   approved - after the Term and Annual Limits
    --   reason   - why approved is less than the cost paid, or null
    type t_course_amount is record (
        allowed   number,
        approved  number,
        reason    varchar2(4000)
    );
    type t_course_amounts is table of t_course_amount index by pls_integer;

    -- -----------------------------------------------------------------
    -- Private helpers
    -- -----------------------------------------------------------------

    -- Returns the claim's status after checking the current user owns it.
    -- A claim that belongs to someone else is reported as not found, so its
    -- existence is not revealed.
    function own_claim_status (
        p_claim_id  in claim.claim_id%type,
        p_lock      in boolean
    ) return claim.status_code%type
    is
        l_owner   claim.employee_id%type;
        l_status  claim.status_code%type;
    begin
        if p_lock then
            select employee_id, status_code
              into l_owner, l_status
              from claim
             where claim_id = p_claim_id
               for update;
        else
            select employee_id, status_code
              into l_owner, l_status
              from claim
             where claim_id = p_claim_id;
        end if;

        if l_owner <> current_employee_id then
            raise no_data_found;
        end if;

        return l_status;
    exception
        when no_data_found then
            raise_application_error(e_not_found, 'Claim ' || p_claim_id || ' was not found.');
    end own_claim_status;

    -- Locks a claim the current user owns and that can still be changed:
    -- a draft, or a claim returned for correction.
    procedure lock_editable_claim (p_claim_id in claim.claim_id%type)
    is
    begin
        if own_claim_status(p_claim_id, p_lock => true) not in ('DRAFT', 'RETURNED') then
            raise_application_error(e_not_editable, 'Only a draft or returned claim can be changed.');
        end if;
    end lock_editable_claim;

    -- Locks a Submitted claim that is waiting for the current user's review
    -- as its manager. Any other claim is reported as not found.
    procedure lock_claim_for_manager (p_claim_id in claim.claim_id%type)
    is
        l_status    claim.status_code%type;
        l_assignee  claim.assignee_id%type;
        l_role      claim.assignee_role%type;
    begin
        select status_code, assignee_id, assignee_role
          into l_status, l_assignee, l_role
          from claim
         where claim_id = p_claim_id
           for update;

        if l_status <> 'SUBMITTED'
           or l_role <> 'MANAGER'
           or l_assignee is null
           or l_assignee <> current_employee_id then
            raise no_data_found;
        end if;
    exception
        when no_data_found then
            raise_application_error(e_not_found, 'Claim ' || p_claim_id || ' is not waiting for your review.');
    end lock_claim_for_manager;

    procedure require_text (p_text in varchar2, p_message in varchar2)
    is
    begin
        if trim(p_text) is null then
            raise_application_error(e_invalid, p_message);
        end if;
    end require_text;

    function claim_of_course (p_course_id in claim_course.course_id%type)
        return claim.claim_id%type
    is
        l_claim_id claim.claim_id%type;
    begin
        select claim_id into l_claim_id from claim_course where course_id = p_course_id;
        return l_claim_id;
    exception
        when no_data_found then
            raise_application_error(e_not_found, 'Course ' || p_course_id || ' was not found.');
    end claim_of_course;

    function claim_of_document (p_document_id in claim_document.document_id%type)
        return claim.claim_id%type
    is
        l_claim_id claim.claim_id%type;
    begin
        select claim_id into l_claim_id from claim_document where document_id = p_document_id;
        return l_claim_id;
    exception
        when no_data_found then
            raise_application_error(e_not_found, 'Document ' || p_document_id || ' was not found.');
    end claim_of_document;

    procedure touch_claim (p_claim_id in claim.claim_id%type)
    is
    begin
        update claim set updated_at = systimestamp where claim_id = p_claim_id;
    end touch_claim;

    procedure log_action (
        p_claim_id     in claim.claim_id%type,
        p_action_code  in varchar2,
        p_from_status  in varchar2,
        p_to_status    in varchar2,
        p_reason       in varchar2 default null
    )
    is
    begin
        insert into claim_action_history (claim_id, action_code, from_status, to_status, actor_id, reason)
        values (p_claim_id, p_action_code, p_from_status, p_to_status, current_employee_id, p_reason);
    end log_action;

    procedure check_term (
        p_school_id        in claim.school_id%type,
        p_term_name        in claim.term_name%type,
        p_term_start_date  in claim.term_start_date%type,
        p_term_end_date    in claim.term_end_date%type
    )
    is
    begin
        if p_school_id is null or trim(p_term_name) is null
           or p_term_start_date is null or p_term_end_date is null then
            raise_application_error(e_invalid, 'School, term name, term start and term end are required.');
        end if;
        if p_term_end_date <= p_term_start_date then
            raise_application_error(e_invalid, 'The term must end after it starts.');
        end if;
    end check_term;

    procedure check_course (
        p_course_number  in claim_course.course_number%type,
        p_course_title   in claim_course.course_title%type,
        p_cost_paid      in claim_course.cost_paid%type
    )
    is
    begin
        if trim(p_course_number) is null or trim(p_course_title) is null or p_cost_paid is null then
            raise_application_error(e_invalid, 'Course number, title and cost paid are required.');
        end if;
        if p_cost_paid < 0 then
            raise_application_error(e_invalid, 'Cost paid cannot be negative.');
        end if;
    end check_course;

    -- Every course id must belong to the given claim.
    procedure check_courses_on_claim (
        p_claim_id    in claim.claim_id%type,
        p_course_ids  in apex_t_number
    )
    is
        l_foreign pls_integer;
    begin
        if p_course_ids is null or p_course_ids.count = 0 then
            return;
        end if;

        select count(*)
          into l_foreign
          from table(p_course_ids) t
         where not exists (select 1
                             from claim_course c
                            where c.course_id = t.column_value
                              and c.claim_id  = p_claim_id);

        if l_foreign > 0 then
            raise_application_error(e_invalid, 'A document can only cover courses on its own claim.');
        end if;
    end check_courses_on_claim;

    procedure replace_document_links (
        p_document_id  in claim_document.document_id%type,
        p_course_ids   in apex_t_number
    )
    is
    begin
        delete from claim_document_course where document_id = p_document_id;

        if p_course_ids is not null and p_course_ids.count > 0 then
            insert into claim_document_course (document_id, course_id)
            select distinct p_document_id, t.column_value
              from table(p_course_ids) t;
        end if;
    end replace_document_links;

    -- Locks a claim that is waiting for HR Benefits, for an HR Benefits
    -- reviewer. Any other claim or user is reported as not found.
    -- Reviewers can't decide their own claim.
    procedure lock_claim_for_hr (p_claim_id in claim.claim_id%type)
    is
        l_status  claim.status_code%type;
        l_owner   claim.employee_id%type;
    begin
        select status_code, employee_id
          into l_status, l_owner
          from claim
         where claim_id = p_claim_id
           for update;

        if l_status <> 'ENDORSED' or claims_access.has_role(claims_access.c_hr_benefits) <> 'Y' then
            raise no_data_found;
        end if;

        if l_owner = current_employee_id then
            raise_application_error(e_invalid,
                'You cannot review your own claim. Ask another HR Benefits reviewer.');
        end if;
    exception
        when no_data_found then
            raise_application_error(e_not_found,
                'Claim ' || p_claim_id || ' is not waiting for HR Benefits review.');
    end lock_claim_for_hr;

    -- Locks an approved claim that is awaiting payment, for a Payroll user.
    -- Any other claim or user is reported as not found. Payroll can't
    -- record payment on their own claim.
    procedure lock_claim_for_payroll (p_claim_id in claim.claim_id%type)
    is
        l_status  claim.status_code%type;
        l_owner   claim.employee_id%type;
    begin
        select status_code, employee_id
          into l_status, l_owner
          from claim
         where claim_id = p_claim_id
           for update;

        if l_status <> 'APPROVED' or claims_access.has_role(claims_access.c_payroll) <> 'Y' then
            raise no_data_found;
        end if;

        if l_owner = current_employee_id then
            raise_application_error(e_invalid,
                'You cannot record payment on your own claim. Ask another Payroll specialist.');
        end if;
    exception
        when no_data_found then
            raise_application_error(e_not_found,
                'Claim ' || p_claim_id || ' is not awaiting payment.');
    end lock_claim_for_payroll;

    -- 1234.5 -> $1,234.50
    function money (p_amount in number) return varchar2
    is
    begin
        return '$' || trim(to_char(nvl(p_amount, 0), '999G999G990D00',
                                   'NLS_NUMERIC_CHARACTERS=''.,'''));
    end money;

    -- True if a course was added, removed, or had its number, title or
    -- stated purpose changed since HR Benefits returned the claim.
    function courses_changed (p_claim_id in claim.claim_id%type) return boolean
    is
        l_differences pls_integer;
    begin
        select count(*)
          into l_differences
          from ((select course_number, course_title, job_relation
                   from claim_course
                  where claim_id = p_claim_id
                 minus
                 select course_number, course_title, job_relation
                   from claim_return_snapshot
                  where claim_id = p_claim_id)
                union all
                (select course_number, course_title, job_relation
                   from claim_return_snapshot
                  where claim_id = p_claim_id
                 minus
                 select course_number, course_title, job_relation
                   from claim_course
                  where claim_id = p_claim_id));

        return l_differences > 0;
    end courses_changed;

    -- The manager who last endorsed the claim, or the employee's current
    -- manager if no one has (or null if there is neither).
    function endorsing_manager (p_claim_id in claim.claim_id%type)
        return employee.employee_id%type
    is
        l_manager_id employee.employee_id%type;
    begin
        select max(h.actor_id) keep (dense_rank last order by h.acted_at, h.history_id)
          into l_manager_id
          from claim_action_history h
         where h.claim_id    = p_claim_id
           and h.action_code = 'ENDORSED';

        if l_manager_id is null then
            select e.manager_id
              into l_manager_id
              from claim c
              join employee e on e.employee_id = c.employee_id
             where c.claim_id = p_claim_id;
        end if;

        return l_manager_id;
    end endorsing_manager;

    -- The amounts for every course on a claim (see t_course_amounts).
    -- The one place the reimbursement is worked out; the public amount
    -- functions and hr_decide_claim all read it.
    function evaluate_claim (p_claim_id in claim.claim_id%type) return t_course_amounts
    is
        l_result     t_course_amounts;
        l_claim      claim%rowtype;
        l_term_left  number := term_limit_remaining(p_claim_id);
        l_year_left  number := annual_limit_remaining(p_claim_id);
        l_cap        number;
        l_cap_label  varchar2(200);
        l_allowed    number;
        l_approved   number;
        l_reasons    apex_t_varchar2;

        -- "Proof of payment could not be verified." + " " + the reviewer's note
        function with_note (p_text in varchar2, p_note in varchar2) return varchar2
        is
        begin
            return p_text || case when trim(p_note) is not null then ' ' || trim(p_note) end;
        end with_note;
    begin
        select * into l_claim from claim where claim_id = p_claim_id;

        if l_year_left < l_term_left then
            l_cap       := l_year_left;
            l_cap_label := 'the ' || money(policy_value('ANNUAL_LIMIT')) || ' annual limit for '
                           || academic_year_of(p_claim_id);
        else
            l_cap       := l_term_left;
            l_cap_label := 'the ' || money(policy_value('TERM_LIMIT')) || ' term limit';
        end if;

        for r in (select *
                    from claim_course
                   where claim_id = p_claim_id
                   order by course_number)
        loop
            l_reasons := apex_t_varchar2();

            if l_claim.eligibility_verified = 'N' then
                l_allowed := 0;
                apex_string.push(l_reasons,
                    with_note('Not reimbursed: you were not an eligible employee for this term.',
                              l_claim.eligibility_note));
            elsif r.payment_verified = 'N' then
                l_allowed := 0;
                apex_string.push(l_reasons,
                    with_note('Not reimbursed: proof of payment could not be verified.', r.hr_note));
            elsif r.grade_passing = 'N' then
                l_allowed := 0;
                apex_string.push(l_reasons,
                    with_note('Not reimbursed: the final grade ' || r.final_grade
                              || ' is not a passing grade (C or better, or Pass).', r.hr_note));
            else
                l_allowed := least(nvl(r.eligible_cost, 0), r.cost_paid);
                if r.eligible_cost < r.cost_paid then
                    apex_string.push(l_reasons,
                        with_note('Eligible cost reduced from ' || money(r.cost_paid)
                                  || ' to ' || money(r.eligible_cost) || '.', r.hr_note));
                end if;
            end if;

            l_approved := least(l_allowed, greatest(l_cap, 0));
            if l_approved < l_allowed then
                apex_string.push(l_reasons,
                    'Reduced by ' || money(l_allowed - l_approved)
                    || ' to stay within ' || l_cap_label || '.');
            end if;
            l_cap := l_cap - l_approved;

            l_result(r.course_id).allowed  := l_allowed;
            l_result(r.course_id).approved := l_approved;
            l_result(r.course_id).reason   :=
                case when l_reasons.count > 0
                     then substr(apex_string.join(l_reasons, ' '), 1, 4000)
                end;
        end loop;

        return l_result;
    end evaluate_claim;

    -- -----------------------------------------------------------------
    -- Public operations
    -- -----------------------------------------------------------------

    function current_employee_id return employee.employee_id%type
    is
        l_employee_id employee.employee_id%type;
    begin
        select employee_id
          into l_employee_id
          from employee
         where apex_username = upper(coalesce(sys_context('APEX$SESSION', 'APP_USER'), user));
        return l_employee_id;
    exception
        when no_data_found then
            raise_application_error(e_no_employee,
                'Your user account is not linked to an employee record. Contact HR Benefits.');
    end current_employee_id;

    function create_claim (
        p_school_id        in claim.school_id%type,
        p_term_name        in claim.term_name%type,
        p_term_start_date  in claim.term_start_date%type,
        p_term_end_date    in claim.term_end_date%type
    ) return claim.claim_id%type
    is
        l_employee_id  employee.employee_id%type := current_employee_id;
        l_claim_id     claim.claim_id%type;
    begin
        check_term(p_school_id, p_term_name, p_term_start_date, p_term_end_date);

        insert into claim (employee_id, school_id, term_name, term_start_date, term_end_date,
                           status_code, assignee_id, assignee_role)
        values (l_employee_id, p_school_id, trim(p_term_name), trunc(p_term_start_date), trunc(p_term_end_date),
                'DRAFT', l_employee_id, 'EMPLOYEE')
        returning claim_id into l_claim_id;

        return l_claim_id;
    end create_claim;

    procedure update_claim (
        p_claim_id         in claim.claim_id%type,
        p_school_id        in claim.school_id%type,
        p_term_name        in claim.term_name%type,
        p_term_start_date  in claim.term_start_date%type,
        p_term_end_date    in claim.term_end_date%type
    )
    is
    begin
        lock_editable_claim(p_claim_id);
        check_term(p_school_id, p_term_name, p_term_start_date, p_term_end_date);

        update claim
           set school_id       = p_school_id,
               term_name       = trim(p_term_name),
               term_start_date = trunc(p_term_start_date),
               term_end_date   = trunc(p_term_end_date),
               updated_at      = systimestamp
         where claim_id = p_claim_id;
    end update_claim;

    function add_course (
        p_claim_id       in claim_course.claim_id%type,
        p_course_number  in claim_course.course_number%type,
        p_course_title   in claim_course.course_title%type,
        p_cost_paid      in claim_course.cost_paid%type,
        p_job_relation   in claim_course.job_relation%type default null
    ) return claim_course.course_id%type
    is
        l_course_id claim_course.course_id%type;
    begin
        lock_editable_claim(p_claim_id);
        check_course(p_course_number, p_course_title, p_cost_paid);

        insert into claim_course (claim_id, course_number, course_title, cost_paid, job_relation)
        values (p_claim_id, trim(p_course_number), trim(p_course_title), p_cost_paid, trim(p_job_relation))
        returning course_id into l_course_id;

        touch_claim(p_claim_id);
        return l_course_id;
    exception
        when dup_val_on_index then
            raise_application_error(e_invalid, 'Course ' || trim(p_course_number) || ' is already on this claim.');
    end add_course;

    procedure update_course (
        p_course_id      in claim_course.course_id%type,
        p_course_number  in claim_course.course_number%type,
        p_course_title   in claim_course.course_title%type,
        p_cost_paid      in claim_course.cost_paid%type,
        p_job_relation   in claim_course.job_relation%type default null
    )
    is
        l_claim_id claim.claim_id%type := claim_of_course(p_course_id);
    begin
        lock_editable_claim(l_claim_id);
        check_course(p_course_number, p_course_title, p_cost_paid);

        update claim_course
           set course_number = trim(p_course_number),
               course_title  = trim(p_course_title),
               cost_paid     = p_cost_paid,
               job_relation  = trim(p_job_relation)
         where course_id = p_course_id;

        touch_claim(l_claim_id);
    exception
        when dup_val_on_index then
            raise_application_error(e_invalid, 'Course ' || trim(p_course_number) || ' is already on this claim.');
    end update_course;

    procedure remove_course (p_course_id in claim_course.course_id%type)
    is
        l_claim_id claim.claim_id%type := claim_of_course(p_course_id);
    begin
        lock_editable_claim(l_claim_id);
        delete from claim_course where course_id = p_course_id;  -- document links cascade
        touch_claim(l_claim_id);
    end remove_course;

    function add_document (
        p_claim_id       in claim_document.claim_id%type,
        p_doc_type_code  in claim_document.doc_type_code%type,
        p_file_name      in claim_document.file_name%type,
        p_mime_type      in claim_document.mime_type%type,
        p_file_content   in claim_document.file_content%type,
        p_course_ids     in apex_t_number default null
    ) return claim_document.document_id%type
    is
        l_document_id claim_document.document_id%type;
    begin
        lock_editable_claim(p_claim_id);

        if p_doc_type_code is null then
            raise_application_error(e_invalid, 'Choose a document type.');
        end if;
        if p_file_content is null or dbms_lob.getlength(p_file_content) = 0 then
            raise_application_error(e_invalid, 'Choose a file to upload.');
        end if;
        -- Check before inserting so a bad course list changes nothing.
        check_courses_on_claim(p_claim_id, p_course_ids);

        insert into claim_document (claim_id, doc_type_code, file_name, mime_type, file_content)
        values (p_claim_id, p_doc_type_code, p_file_name,
                nvl(p_mime_type, 'application/octet-stream'), p_file_content)
        returning document_id into l_document_id;

        replace_document_links(l_document_id, p_course_ids);
        touch_claim(p_claim_id);
        return l_document_id;
    end add_document;

    procedure set_document_courses (
        p_document_id  in claim_document.document_id%type,
        p_course_ids   in apex_t_number
    )
    is
        l_claim_id claim.claim_id%type := claim_of_document(p_document_id);
    begin
        lock_editable_claim(l_claim_id);
        check_courses_on_claim(l_claim_id, p_course_ids);
        replace_document_links(p_document_id, p_course_ids);
        touch_claim(l_claim_id);
    end set_document_courses;

    procedure remove_document (p_document_id in claim_document.document_id%type)
    is
        l_claim_id claim.claim_id%type := claim_of_document(p_document_id);
    begin
        lock_editable_claim(l_claim_id);
        delete from claim_document where document_id = p_document_id;  -- links cascade
        touch_claim(l_claim_id);
    end remove_document;

    function submit_problems (p_claim_id in claim.claim_id%type) return apex_t_varchar2
    is
        l_problems     apex_t_varchar2 := apex_t_varchar2();
        l_status       claim.status_code%type;
        l_claim        claim%rowtype;
        l_manager_id   employee.manager_id%type;
        l_course_count pls_integer;
    begin
        if p_claim_id is null then
            return l_problems;
        end if;

        l_status := own_claim_status(p_claim_id, p_lock => false);
        if l_status not in ('DRAFT', 'RETURNED') then
            apex_string.push(l_problems, 'This claim has already been submitted.');
            return l_problems;
        end if;

        select * into l_claim from claim where claim_id = p_claim_id;
        select manager_id into l_manager_id from employee where employee_id = l_claim.employee_id;
        select count(*) into l_course_count from claim_course where claim_id = p_claim_id;

        -- Claims are filed after the term ends.
        if l_claim.term_end_date >= trunc(sysdate) then
            apex_string.push(l_problems,
                'You can submit this claim after the term ends on '
                || to_char(l_claim.term_end_date, 'fmMonth DD, YYYY') || '.');
        end if;

        if l_course_count = 0 then
            apex_string.push(l_problems, 'Add at least one course.');
        end if;

        -- The manager needs the stated connection to the employee's work (PBI #2).
        for r in (select course_number
                    from claim_course
                   where claim_id = p_claim_id
                     and trim(job_relation) is null
                   order by course_number)
        loop
            apex_string.push(l_problems, 'Explain how ' || r.course_number || ' relates to your work.');
        end loop;

        -- Every course must be covered by each required document type.
        for r in (select dt.doc_type_label, c.course_number
                    from document_type dt
                   cross join claim_course c
                   where dt.is_required = 'Y'
                     and c.claim_id = p_claim_id
                     and not exists (select 1
                                       from claim_document d
                                       join claim_document_course dc on dc.document_id = d.document_id
                                      where d.claim_id      = p_claim_id
                                        and d.doc_type_code = dt.doc_type_code
                                        and dc.course_id    = c.course_id)
                   order by dt.sort_order, c.course_number)
        loop
            apex_string.push(l_problems,
                'Attach a ' || lower(r.doc_type_label) || ' that covers ' || r.course_number || '.');
        end loop;

        -- A new claim goes to the direct manager. A returned claim goes back to
        -- whoever returned it, so it does not need a manager on record.
        if l_status = 'DRAFT' and l_manager_id is null then
            apex_string.push(l_problems,
                'Your employee record has no direct manager, so the claim cannot be sent for review. '
                || 'Contact HR Benefits.');
        end if;

        return l_problems;
    end submit_problems;

    procedure submit_claim (
        p_claim_id  in claim.claim_id%type,
        p_response  in varchar2 default null
    )
    is
        l_problems     apex_t_varchar2;
        l_status       claim.status_code%type;
        l_returned_by  claim.returned_by_id%type;
        l_return_role  claim.returned_by_role%type;
        l_manager_id   employee.manager_id%type;
    begin
        lock_editable_claim(p_claim_id);

        l_problems := submit_problems(p_claim_id);
        if l_problems.count > 0 then
            raise_application_error(e_cannot_submit,
                substr('The claim was saved but not submitted. '
                       || apex_string.join(l_problems, ' '), 1, 2000));
        end if;

        select c.status_code, c.returned_by_id, c.returned_by_role, e.manager_id
          into l_status, l_returned_by, l_return_role, l_manager_id
          from claim c
          join employee e on e.employee_id = c.employee_id
         where c.claim_id = p_claim_id;

        if l_status = 'DRAFT' then
            -- First submission: to the direct manager.
            update claim
               set status_code   = 'SUBMITTED',
                   assignee_id   = l_manager_id,
                   assignee_role = 'MANAGER',
                   submitted_at  = systimestamp,
                   updated_at    = systimestamp
             where claim_id = p_claim_id;

            log_action(p_claim_id, 'SUBMITTED', 'DRAFT', 'SUBMITTED');

        elsif l_return_role = 'MANAGER' then
            -- Correction: back to the same manager who returned it, even if the
            -- employee's manager has changed since.
            update claim
               set status_code      = 'SUBMITTED',
                   assignee_id      = l_returned_by,
                   assignee_role    = 'MANAGER',
                   returned_by_id   = null,
                   returned_by_role = null,
                   return_reason    = null,
                   updated_at       = systimestamp
             where claim_id = p_claim_id;

            log_action(p_claim_id, 'RESUBMITTED', 'RETURNED', 'SUBMITTED', trim(p_response));

        elsif l_return_role = 'HR_BENEFITS' then
            if courses_changed(p_claim_id) then
                -- A course or its stated purpose changed: the manager reviews
                -- the revised claim before HR continues.
                l_manager_id := endorsing_manager(p_claim_id);
                if l_manager_id is null then
                    raise_application_error(e_cannot_submit,
                        'You changed a course, so a manager must review the claim again, but your '
                        || 'employee record has no direct manager. Contact HR Benefits.');
                end if;

                update claim
                   set status_code      = 'SUBMITTED',
                       assignee_id      = l_manager_id,
                       assignee_role    = 'MANAGER',
                       returned_by_id   = null,
                       returned_by_role = null,
                       return_reason    = null,
                       updated_at       = systimestamp
                 where claim_id = p_claim_id;

                log_action(p_claim_id, 'RESUBMITTED', 'RETURNED', 'SUBMITTED', trim(p_response));
            else
                -- Only evidence changed: straight back to HR Benefits.
                update claim
                   set status_code      = 'ENDORSED',
                       assignee_id      = null,
                       assignee_role    = 'HR_BENEFITS',
                       returned_by_id   = null,
                       returned_by_role = null,
                       return_reason    = null,
                       updated_at       = systimestamp
                 where claim_id = p_claim_id;

                log_action(p_claim_id, 'RESUBMITTED', 'RETURNED', 'ENDORSED', trim(p_response));
            end if;

            delete from claim_return_snapshot where claim_id = p_claim_id;

        else
            raise_application_error(e_invalid, 'This claim cannot be resubmitted. Contact HR Benefits.');
        end if;
    end submit_claim;

    procedure endorse_claim (
        p_claim_id  in claim.claim_id%type,
        p_comment   in varchar2 default null
    )
    is
    begin
        lock_claim_for_manager(p_claim_id);

        -- HR Benefits works as a team, so no single person is assigned.
        update claim
           set status_code   = 'ENDORSED',
               assignee_id   = null,
               assignee_role = 'HR_BENEFITS',
               updated_at    = systimestamp
         where claim_id = p_claim_id;

        log_action(p_claim_id, 'ENDORSED', 'SUBMITTED', 'ENDORSED', trim(p_comment));
    end endorse_claim;

    procedure return_claim (
        p_claim_id  in claim.claim_id%type,
        p_question  in varchar2
    )
    is
        l_manager_id employee.employee_id%type := current_employee_id;
    begin
        lock_claim_for_manager(p_claim_id);
        require_text(p_question, 'Enter the question the employee needs to answer.');

        update claim
           set status_code      = 'RETURNED',
               assignee_id      = employee_id,          -- the claim's own employee
               assignee_role    = 'EMPLOYEE',
               returned_by_id   = l_manager_id,
               returned_by_role = 'MANAGER',
               return_reason    = trim(p_question),
               updated_at       = systimestamp
         where claim_id = p_claim_id;

        log_action(p_claim_id, 'RETURNED', 'SUBMITTED', 'RETURNED', trim(p_question));
    end return_claim;

    procedure decline_claim (
        p_claim_id  in claim.claim_id%type,
        p_reason    in varchar2
    )
    is
    begin
        lock_claim_for_manager(p_claim_id);
        require_text(p_reason, 'Enter the reason for declining the claim.');

        update claim
           set status_code    = 'DECLINED',
               assignee_id    = null,
               assignee_role  = null,
               decline_reason = trim(p_reason),
               closed_at      = systimestamp,
               updated_at     = systimestamp
         where claim_id = p_claim_id;

        log_action(p_claim_id, 'DECLINED', 'SUBMITTED', 'DECLINED', trim(p_reason));
    end decline_claim;

    -- -----------------------------------------------------------------
    -- HR Benefits review (PBI #3): rules and amounts
    -- -----------------------------------------------------------------

    function policy_value (p_setting_code in varchar2) return number
    is
        l_value policy_setting.setting_value%type;
    begin
        select setting_value
          into l_value
          from policy_setting
         where setting_code = upper(p_setting_code);
        return l_value;
    exception
        when no_data_found then
            raise_application_error(e_invalid,
                'Policy setting ' || upper(p_setting_code) || ' is missing. Contact HR Benefits.');
    end policy_value;

    function is_passing_grade (p_grade in varchar2) return varchar2
    is
        l_grade varchar2(4000) := upper(replace(trim(p_grade), ' '));
    begin
        if l_grade is null then
            return null;
        end if;
        return case when l_grade in ('A+', 'A', 'A-', 'B+', 'B', 'B-', 'C+', 'C', 'P', 'PASS')
                    then 'Y' else 'N' end;
    end is_passing_grade;

    function default_academic_year (p_term_start_date in date) return varchar2
    is
        l_first_year pls_integer := extract(year from p_term_start_date);
    begin
        if p_term_start_date is null then
            return null;
        end if;
        if extract(month from p_term_start_date) < 7 then
            l_first_year := l_first_year - 1;
        end if;
        return l_first_year || '-' || (l_first_year + 1);
    end default_academic_year;

    function academic_year_of (p_claim_id in claim.claim_id%type) return varchar2
    is
        l_year claim.academic_year%type;
    begin
        select nvl(academic_year, default_academic_year(term_start_date))
          into l_year
          from claim
         where claim_id = p_claim_id;
        return l_year;
    exception
        when no_data_found then
            return null;
    end academic_year_of;

    function eligibility_findings (p_claim_id in claim.claim_id%type) return varchar2
    is
        l_findings      apex_t_varchar2 := apex_t_varchar2();
        l_service_days  number := policy_value('SERVICE_DAYS');
    begin
        for r in (select e.is_active, e.is_full_time, e.hire_date, c.term_start_date
                    from claim c
                    join employee e on e.employee_id = c.employee_id
                   where c.claim_id = p_claim_id)
        loop
            if r.is_active = 'N' then
                apex_string.push(l_findings, 'Not active.');
            end if;
            if r.is_full_time = 'N' then
                apex_string.push(l_findings, 'Not full-time.');
            end if;
            if r.hire_date + l_service_days > r.term_start_date then
                apex_string.push(l_findings,
                    'Fewer than ' || l_service_days || ' days of service when the term started on '
                    || to_char(r.term_start_date, 'fmMonth DD, YYYY') || ' (reached '
                    || to_char(r.hire_date + l_service_days, 'fmMonth DD, YYYY') || ').');
            end if;
        end loop;

        return case when l_findings.count > 0 then apex_string.join(l_findings, ' ') end;
    end eligibility_findings;

    function duplicate_of (p_course_id in claim_course.course_id%type) return varchar2
    is
        l_claims varchar2(4000);
    begin
        select listagg('claim ' || o.claim_id || ' (' || o.term_name || ')', ', ')
                   within group (order by o.term_start_date, o.claim_id)
          into l_claims
          from claim_course cc
          join claim c         on c.claim_id     = cc.claim_id
          join claim o         on o.employee_id  = c.employee_id
                              and o.school_id    = c.school_id
                              and o.claim_id    <> c.claim_id
          join claim_course oc on oc.claim_id    = o.claim_id
                              and upper(oc.course_number) = upper(cc.course_number)
         where cc.course_id = p_course_id
           and o.status_code not in ('DRAFT', 'DECLINED');

        return case when l_claims is not null
                    then 'Possible duplicate: also claimed on ' || l_claims || '.' end;
    end duplicate_of;

    -- Approved and paid claims count against the limits; drafts, claims in
    -- review, and declined claims do not. The claim itself is left out.
    -- Limits are per school, using its calendar (see the spec).
    function term_limit_remaining (p_claim_id in claim.claim_id%type) return number
    is
        l_used number;
    begin
        select nvl(sum(o.approved_amount), 0)
          into l_used
          from claim c
          join claim o on o.employee_id     = c.employee_id
                      and o.school_id       = c.school_id
                      and o.term_start_date = c.term_start_date
                      and o.claim_id       <> c.claim_id
         where c.claim_id = p_claim_id
           and o.status_code in ('APPROVED', 'PAID');

        return greatest(policy_value('TERM_LIMIT') - l_used, 0);
    end term_limit_remaining;

    function annual_limit_remaining (p_claim_id in claim.claim_id%type) return number
    is
        l_used number;
    begin
        select nvl(sum(o.approved_amount), 0)
          into l_used
          from claim c
          join claim o on o.employee_id = c.employee_id
                      and o.school_id   = c.school_id
                      and o.claim_id   <> c.claim_id
         where c.claim_id = p_claim_id
           and o.status_code in ('APPROVED', 'PAID')
           and nvl(o.academic_year, default_academic_year(o.term_start_date))
             = nvl(c.academic_year, default_academic_year(c.term_start_date));

        return greatest(policy_value('ANNUAL_LIMIT') - l_used, 0);
    end annual_limit_remaining;

    function course_approved_amount (p_course_id in claim_course.course_id%type) return number
    is
        l_amounts t_course_amounts;
    begin
        l_amounts := evaluate_claim(claim_of_course(p_course_id));
        return l_amounts(p_course_id).approved;
    end course_approved_amount;

    function course_decision_reason (p_course_id in claim_course.course_id%type) return varchar2
    is
        l_amounts t_course_amounts;
    begin
        l_amounts := evaluate_claim(claim_of_course(p_course_id));
        return l_amounts(p_course_id).reason;
    end course_decision_reason;

    function claim_approved_total (p_claim_id in claim.claim_id%type) return number
    is
        l_amounts  t_course_amounts := evaluate_claim(p_claim_id);
        l_id       pls_integer      := l_amounts.first;
        l_total    number           := 0;
    begin
        while l_id is not null loop
            l_total := l_total + l_amounts(l_id).approved;
            l_id    := l_amounts.next(l_id);
        end loop;
        return l_total;
    end claim_approved_total;

    function decision_problems (p_claim_id in claim.claim_id%type) return apex_t_varchar2
    is
        l_problems  apex_t_varchar2 := apex_t_varchar2();
        l_claim     claim%rowtype;
    begin
        if p_claim_id is null then
            return l_problems;
        end if;

        if claims_access.has_role(claims_access.c_hr_benefits) <> 'Y' then
            apex_string.push(l_problems, 'Only HR Benefits can decide a claim.');
            return l_problems;
        end if;

        begin
            select * into l_claim from claim where claim_id = p_claim_id;
        exception
            when no_data_found then
                apex_string.push(l_problems, 'Claim ' || p_claim_id || ' was not found.');
                return l_problems;
        end;

        if l_claim.status_code <> 'ENDORSED' then
            apex_string.push(l_problems, 'This claim is not waiting for an HR Benefits decision.');
            return l_problems;
        end if;

        if l_claim.employee_id = claims_access.current_employee_id then
            apex_string.push(l_problems, 'You cannot review your own claim.');
        end if;

        if l_claim.eligibility_verified is null then
            apex_string.push(l_problems, 'Verify the employee''s eligibility.');
        end if;

        -- An ineligible employee gets nothing, so the courses needn't be checked.
        if nvl(l_claim.eligibility_verified, 'Y') = 'Y' then
            for r in (select course_number, payment_verified, final_grade, grade_passing, eligible_cost
                        from claim_course
                       where claim_id = p_claim_id
                       order by course_number)
            loop
                if r.payment_verified is null then
                    apex_string.push(l_problems, 'Verify proof of payment for ' || r.course_number || '.');
                elsif r.payment_verified = 'Y' then
                    if r.final_grade is null then
                        apex_string.push(l_problems,
                            'Enter the final grade for ' || r.course_number || ' from the grade report.');
                    elsif r.grade_passing = 'Y' and r.eligible_cost is null then
                        apex_string.push(l_problems, 'Set the eligible cost for ' || r.course_number || '.');
                    end if;
                end if;
            end loop;
        end if;

        return l_problems;
    end decision_problems;

    -- -----------------------------------------------------------------
    -- HR Benefits review (PBI #3): actions
    -- -----------------------------------------------------------------

    procedure hr_set_academic_year (
        p_claim_id       in claim.claim_id%type,
        p_academic_year  in claim.academic_year%type
    )
    is
        l_year varchar2(30) := trim(p_academic_year);
    begin
        lock_claim_for_hr(p_claim_id);

        if l_year is not null
           and not (    regexp_like(l_year, '^[0-9]{4}-[0-9]{4}$')
                    and to_number(substr(l_year, 6, 4)) = to_number(substr(l_year, 1, 4)) + 1) then
            raise_application_error(e_invalid, 'Enter the academic year as two years in a row, for example 2025-2026.');
        end if;

        update claim
           set academic_year  = l_year,
               hr_reviewer_id = current_employee_id,
               updated_at     = systimestamp
         where claim_id = p_claim_id;
    end hr_set_academic_year;

    procedure hr_verify_eligibility (
        p_claim_id     in claim.claim_id%type,
        p_is_eligible  in varchar2,
        p_note         in varchar2 default null
    )
    is
    begin
        lock_claim_for_hr(p_claim_id);

        if p_is_eligible is null or p_is_eligible not in ('Y', 'N') then
            raise_application_error(e_invalid, 'Choose whether the employee is eligible.');
        end if;
        if p_is_eligible = 'N' then
            require_text(p_note, 'Explain why the employee is not eligible. The employee will see it.');
        end if;

        update claim
           set eligibility_verified = p_is_eligible,
               eligibility_note     = trim(p_note),
               hr_reviewer_id       = current_employee_id,
               updated_at           = systimestamp
         where claim_id = p_claim_id;
    end hr_verify_eligibility;

    procedure hr_verify_course (
        p_course_id         in claim_course.course_id%type,
        p_payment_verified  in varchar2,
        p_final_grade       in varchar2,
        p_eligible_cost     in number,
        p_note              in varchar2 default null
    )
    is
        l_claim_id   claim.claim_id%type := claim_of_course(p_course_id);
        l_cost_paid  claim_course.cost_paid%type;
        l_duplicate  varchar2(4000);
        l_me         employee.employee_id%type;
    begin
        lock_claim_for_hr(l_claim_id);
        l_me := current_employee_id;

        select cost_paid into l_cost_paid from claim_course where course_id = p_course_id;
        l_duplicate := duplicate_of(p_course_id);

        if p_payment_verified is not null and p_payment_verified not in ('Y', 'N') then
            raise_application_error(e_invalid, 'Proof of payment must be verified (Y) or not verified (N).');
        end if;
        if length(trim(p_final_grade)) > 10 then
            raise_application_error(e_invalid, 'Enter the grade as shown on the grade report, e.g. A, B+, C or Pass.');
        end if;
        if p_eligible_cost < 0 then
            raise_application_error(e_invalid, 'The eligible cost cannot be negative.');
        end if;
        if p_eligible_cost > l_cost_paid then
            raise_application_error(e_invalid,
                'The eligible cost cannot be more than the ' || money(l_cost_paid) || ' the employee paid.');
        end if;

        if p_payment_verified = 'N' then
            require_text(p_note, 'Explain why proof of payment could not be verified. The employee will see it.');
        end if;
        if p_eligible_cost < l_cost_paid then
            require_text(p_note, 'Explain why the eligible cost is less than the cost paid. The employee will see it.');
        end if;
        if l_duplicate is not null and p_eligible_cost > 0 then
            require_text(p_note, l_duplicate || ' Explain why it is still eligible, or set its eligible cost to 0.');
        end if;

        update claim_course
           set payment_verified = p_payment_verified,
               final_grade      = upper(trim(p_final_grade)),
               grade_passing    = is_passing_grade(p_final_grade),
               eligible_cost    = p_eligible_cost,
               hr_note          = trim(p_note),
               verified_by_id   = l_me,
               verified_at      = systimestamp
         where course_id = p_course_id;

        update claim
           set hr_reviewer_id = l_me,
               updated_at     = systimestamp
         where claim_id = l_claim_id;
    end hr_verify_course;

    procedure hr_return_claim (
        p_claim_id  in claim.claim_id%type,
        p_missing   in varchar2
    )
    is
        l_me employee.employee_id%type;
    begin
        lock_claim_for_hr(p_claim_id);
        require_text(p_missing, 'Say what is missing or needs to be corrected.');
        l_me := current_employee_id;

        -- Remember the courses, to tell on resubmit whether the manager
        -- needs to see the claim again.
        delete from claim_return_snapshot where claim_id = p_claim_id;
        insert into claim_return_snapshot (claim_id, course_number, course_title, job_relation)
        select claim_id, course_number, course_title, job_relation
          from claim_course
         where claim_id = p_claim_id;

        update claim
           set status_code      = 'RETURNED',
               assignee_id      = employee_id,          -- the claim's own employee
               assignee_role    = 'EMPLOYEE',
               returned_by_id   = l_me,
               returned_by_role = 'HR_BENEFITS',
               return_reason    = trim(p_missing),
               hr_reviewer_id   = l_me,
               updated_at       = systimestamp
         where claim_id = p_claim_id;

        log_action(p_claim_id, 'RETURNED', 'ENDORSED', 'RETURNED', trim(p_missing));
    end hr_return_claim;

    procedure hr_decide_claim (
        p_claim_id  in claim.claim_id%type,
        p_note      in varchar2 default null
    )
    is
        l_problems   apex_t_varchar2;
        l_amounts    t_course_amounts;
        l_total      number := 0;
        l_requested  number := 0;
        l_decision   claim.decision_code%type;
        l_status     claim.status_code%type;
        l_summary    apex_t_varchar2 := apex_t_varchar2();
        l_me         employee.employee_id%type;
        l_approved   claim_course.approved_amount%type;
        l_reason     claim_course.decision_reason%type;
    begin
        lock_claim_for_hr(p_claim_id);
        l_me := current_employee_id;

        l_problems := decision_problems(p_claim_id);
        if l_problems.count > 0 then
            raise_application_error(e_cannot_decide,
                substr('The claim was not decided. ' || apex_string.join(l_problems, ' '), 1, 2000));
        end if;

        l_amounts := evaluate_claim(p_claim_id);

        for r in (select course_id, course_number, cost_paid
                    from claim_course
                   where claim_id = p_claim_id
                   order by course_number)
        loop
            l_approved := l_amounts(r.course_id).approved;
            l_reason   := l_amounts(r.course_id).reason;

            update claim_course
               set approved_amount = l_approved,
                   decision_reason = l_reason
             where course_id = r.course_id;

            l_total     := l_total + l_approved;
            l_requested := l_requested + r.cost_paid;

            if l_reason is not null then
                apex_string.push(l_summary, r.course_number || ': ' || l_reason);
            end if;
        end loop;

        l_decision := case when l_total = 0          then 'DENIED'
                           when l_total < l_requested then 'PARTIAL'
                           else                            'APPROVED'
                      end;

        if l_decision = 'DENIED' then
            l_status := 'DECLINED';
            update claim
               set status_code     = 'DECLINED',
                   assignee_id     = null,
                   assignee_role   = null,
                   approved_amount = 0,
                   decline_reason  = nvl(trim(p_note),
                                         'None of the courses on this claim can be reimbursed. '
                                         || 'See each course for the reason.'),
                   closed_at       = systimestamp
             where claim_id = p_claim_id;
        else
            l_status := 'APPROVED';
            -- Payroll works as a team, so no single person is assigned.
            update claim
               set status_code     = 'APPROVED',
                   assignee_id     = null,
                   assignee_role   = 'PAYROLL',
                   approved_amount = l_total
             where claim_id = p_claim_id;
        end if;

        update claim
           set decision_code  = l_decision,
               decision_note  = trim(p_note),
               decided_at     = systimestamp,
               hr_reviewer_id = l_me,
               updated_at     = systimestamp
         where claim_id = p_claim_id;

        log_action(p_claim_id, 'DECIDED', 'ENDORSED', l_status,
            substr(case l_decision
                       when 'APPROVED' then 'Approved in full: '
                       when 'PARTIAL'  then 'Partly approved: '
                       else                 'Denied: '
                   end
                   || money(l_total) || ' of ' || money(l_requested) || '.'
                   || case when trim(p_note) is not null then ' ' || trim(p_note) end
                   || case when l_summary.count > 0 then ' ' || apex_string.join(l_summary, ' ') end,
                   1, 4000));
    end hr_decide_claim;

    -- -----------------------------------------------------------------
    -- Payroll (PBI #4)
    -- -----------------------------------------------------------------

    procedure record_payment (
        p_claim_id           in claim.claim_id%type,
        p_paid_amount        in claim.paid_amount%type,
        p_paid_on            in claim.paid_on%type,
        p_payment_reference  in claim.payment_reference%type
    )
    is
        l_claim      claim%rowtype;
        l_me         employee.employee_id%type;
        l_reference  claim.payment_reference%type;
        l_paid_on    date := trunc(p_paid_on);
        l_summary    varchar2(4000);
    begin
        lock_claim_for_payroll(p_claim_id);
        l_me := current_employee_id;

        select * into l_claim from claim where claim_id = p_claim_id;

        if p_paid_amount is null or l_paid_on is null or trim(p_payment_reference) is null then
            raise_application_error(e_invalid, 'Enter the amount paid, the pay date and the payment reference.');
        end if;
        if length(trim(p_payment_reference)) > 60 then
            raise_application_error(e_invalid, 'The payment reference can be at most 60 characters.');
        end if;
        l_reference := trim(p_payment_reference);

        if p_paid_amount <> nvl(l_claim.approved_amount, -1) then
            raise_application_error(e_invalid,
                'The amount paid (' || money(p_paid_amount) || ') does not match the approved amount ('
                || money(l_claim.approved_amount) || '). The claim was not marked paid. '
                || 'Record a payment issue so it can be followed up.');
        end if;
        if l_paid_on > trunc(sysdate) then
            raise_application_error(e_invalid,
                'The pay date cannot be in the future. Record the payment once payroll confirms it was paid.');
        end if;
        if l_claim.decided_at is not null and l_paid_on < trunc(cast(l_claim.decided_at as date)) then
            raise_application_error(e_invalid,
                'The pay date cannot be before the claim was approved on '
                || to_char(l_claim.decided_at, 'fmMonth DD, YYYY') || '.');
        end if;

        begin
            update claim
               set status_code            = 'PAID',
                   assignee_id            = null,
                   assignee_role          = null,
                   paid_amount            = p_paid_amount,
                   paid_on                = l_paid_on,
                   payment_reference      = l_reference,
                   payment_recorded_by_id = l_me,
                   payment_recorded_at    = systimestamp,
                   closed_at              = systimestamp,
                   updated_at             = systimestamp
             where claim_id = p_claim_id;
        exception
            when dup_val_on_index then
                raise_application_error(e_invalid,
                    'Payment reference ' || l_reference || ' is already recorded on another claim.');
        end;

        l_summary := 'Paid ' || money(p_paid_amount) || ' on '
                     || to_char(l_paid_on, 'fmMonth DD, YYYY') || ', reference ' || l_reference || '.';

        -- The claim is paid, so any open payment issue is settled.
        update claim_payment_issue
           set resolved_by_id  = l_me,
               resolved_at     = systimestamp,
               resolution_note = l_summary
         where claim_id    = p_claim_id
           and resolved_at is null;

        log_action(p_claim_id, 'PAYMENT_CONFIRMED', 'APPROVED', 'PAID', l_summary);
    end record_payment;

    procedure record_payment_issue (
        p_claim_id  in claim.claim_id%type,
        p_issue     in varchar2
    )
    is
        l_me employee.employee_id%type;
    begin
        lock_claim_for_payroll(p_claim_id);
        require_text(p_issue, 'Describe why the payment failed, so it can be followed up.');
        l_me := current_employee_id;

        insert into claim_payment_issue (claim_id, issue_note, reported_by_id)
        values (p_claim_id, substr(trim(p_issue), 1, 4000), l_me);

        -- The claim stays approved and awaiting payment.
        touch_claim(p_claim_id);

        log_action(p_claim_id, 'PAYMENT_FAILED', 'APPROVED', 'APPROVED', substr(trim(p_issue), 1, 4000));
    end record_payment_issue;

    procedure resolve_payment_issue (
        p_issue_id  in claim_payment_issue.issue_id%type,
        p_note      in varchar2
    )
    is
        l_claim_id     claim.claim_id%type;
        l_resolved_at  claim_payment_issue.resolved_at%type;
        l_issue        claim_payment_issue.issue_note%type;
    begin
        begin
            select claim_id into l_claim_id from claim_payment_issue where issue_id = p_issue_id;
        exception
            when no_data_found then
                raise_application_error(e_not_found, 'Payment issue ' || p_issue_id || ' was not found.');
        end;

        lock_claim_for_payroll(l_claim_id);
        require_text(p_note, 'Say how the payment issue was resolved.');

        select resolved_at, issue_note
          into l_resolved_at, l_issue
          from claim_payment_issue
         where issue_id = p_issue_id
           for update;

        if l_resolved_at is not null then
            raise_application_error(e_invalid, 'This payment issue has already been resolved.');
        end if;

        update claim_payment_issue
           set resolved_by_id  = current_employee_id,
               resolved_at     = systimestamp,
               resolution_note = substr(trim(p_note), 1, 4000)
         where issue_id = p_issue_id;

        touch_claim(l_claim_id);

        log_action(l_claim_id, 'PAYMENT_ISSUE_RESOLVED', 'APPROVED', 'APPROVED',
            substr('Issue: ' || l_issue || ' Resolution: ' || trim(p_note), 1, 4000));
    end resolve_payment_issue;

end claims_api;
/
