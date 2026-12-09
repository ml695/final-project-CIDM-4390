-- =====================================================================
-- PBI #2: Review the educational purpose
-- Changes to the PBI #1 schema for the manager's review.
-- Run after 01_claim_tables.sql, then re-run db/packages/claims_api.*.
-- =====================================================================

-- New statuses.
insert into claim_status (status_code, status_label, sort_order) values ('RETURNED', 'Returned for Correction', 30);
insert into claim_status (status_code, status_label, sort_order) values ('ENDORSED', 'Endorsed - HR Review',    40);
insert into claim_status (status_code, status_label, sort_order) values ('DECLINED', 'Declined',                90);

-- returned_by_*: who returned the claim, so the correction goes back to
--   the same person. PBI #3 adds HR_BENEFITS returns.
-- return_reason: the question the employee has to answer.
-- decline_reason: shown to the employee once the claim is declined.
-- closed_at: when the claim closed (declined here; paid in PBI #4).
alter table claim add (
    returned_by_id    number         constraint claim_returned_by_fk references employee (employee_id),
    returned_by_role  varchar2(30)   constraint claim_returned_by_role_ck
                                     check (returned_by_role in ('MANAGER', 'HR_BENEFITS')),
    return_reason     varchar2(4000),
    decline_reason    varchar2(4000),
    closed_at         timestamp
);

-- A closed claim has no one left to act on it.
alter table claim modify (assignee_role null);

-- Summary view, now with review details and a ready-made "next action" label.
create or replace view claim_summary_v as
select c.claim_id,
       c.employee_id,
       e.first_name || ' ' || e.last_name                as employee_name,
       c.school_id,
       s.school_name,
       c.term_name,
       c.term_start_date,
       c.term_end_date,
       c.status_code,
       st.status_label,
       nvl(t.course_count, 0)                             as course_count,
       nvl(t.total_cost, 0)                               as total_cost,
       c.assignee_id,
       c.assignee_role,
       case when a.employee_id is not null
            then a.first_name || ' ' || a.last_name
       end                                                as next_action_name,
       rl.role_label                                      as next_action_role,
       -- "Maria Alvarez (Manager)", "HR Benefits", or "No one - claim closed"
       case
           when c.assignee_role is null then 'No one - claim closed'
           when a.employee_id   is null then rl.role_label
           else a.first_name || ' ' || a.last_name || ' (' || rl.role_label || ')'
       end                                                as next_action_label,
       c.returned_by_id,
       c.returned_by_role,
       case when r.employee_id is not null
            then r.first_name || ' ' || r.last_name
       end                                                as returned_by_name,
       c.return_reason,
       c.decline_reason,
       c.submitted_at,
       c.closed_at,
       c.created_at,
       c.updated_at
  from claim c
  join employee e      on e.employee_id  = c.employee_id
  join school s        on s.school_id    = c.school_id
  join claim_status st on st.status_code = c.status_code
  left join employee a on a.employee_id  = c.assignee_id
  left join employee r on r.employee_id  = c.returned_by_id
  left join (select 'EMPLOYEE'    as role_code, 'Employee'    as role_label from dual union all
             select 'MANAGER',                  'Manager'                   from dual union all
             select 'HR_BENEFITS',              'HR Benefits'               from dual union all
             select 'PAYROLL',                  'Payroll'                   from dual) rl
         on rl.role_code = c.assignee_role
  left join (select claim_id,
                    count(*)       as course_count,
                    sum(cost_paid) as total_cost
               from claim_course
              group by claim_id) t
         on t.claim_id = c.claim_id;

commit;
