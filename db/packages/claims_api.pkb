create or replace package body claims_api as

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

        else
            -- PBI #3 adds claims returned by HR Benefits.
            raise_application_error(e_invalid, 'This claim cannot be resubmitted yet. Contact HR Benefits.');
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

end claims_api;
/
