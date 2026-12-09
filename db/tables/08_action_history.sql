-- =====================================================================
-- PBI #7: Claim Action History
-- Tightens the history table created in PBI #1 and adds the view that
-- authorized staff read it through.
--
-- Run order (a fresh install runs every step; an existing one starts at 2):
--   1. db/tables/01_ to 07_ and db/packages/* (PBI #1 to #5)
--   2. this script
--   3. db/data/06_test_data_history.sql (optional)
--
-- Already in place before this PBI:
--   claim_action_history (01_claim_tables.sql): one row per action with
--     actor_id (who), acted_at (when), from/to status and reason.
--   claim_action_history_lock_trg: rejects every UPDATE and DELETE.
--   claims_api.log_action: writes the row in the same transaction as the
--     status change, so an action and its history entry are saved together.
--
-- Actions recorded (claims_api):
--   SUBMITTED               employee submits a draft
--   RESUBMITTED             employee answers a return
--   RETURNED                manager or HR Benefits returns it  (reason)
--   ENDORSED                manager endorses it
--   DECLINED                manager declines it                 (reason)
--   DECIDED                 HR Benefits records the decision    (reason:
--                           amounts, and why any course was reduced or denied)
--   PAYMENT_CONFIRMED       Payroll records the payment         (reason:
--                           amount, date, reference)
--   PAYMENT_FAILED          Payroll records a failed payment    (reason)
--   PAYMENT_ISSUE_RESOLVED  Payroll resolves the issue          (reason)
--
-- Authorized staff: HR Benefits, the only role with access to every claim
-- (PBI #5). Employees, managers and Payroll keep the narrower history
-- regions on their own pages (PBI #2, #3, #4).
-- =====================================================================

-- ---------------------------------------------------------------------
-- Only the actions above can be recorded.
-- ---------------------------------------------------------------------
alter table claim_action_history add constraint cah_action_code_ck
    check (action_code in ('SUBMITTED', 'RESUBMITTED', 'RETURNED', 'ENDORSED', 'DECLINED',
                           'DECIDED', 'PAYMENT_CONFIRMED', 'PAYMENT_FAILED',
                           'PAYMENT_ISSUE_RESOLVED'));

-- ---------------------------------------------------------------------
-- A reason is required wherever one applies: returns, declines,
-- decisions (which carry the reason for any reduced or denied amount) and
-- payment issues. claims_api already asks for these; the constraint makes
-- sure nothing else can leave them out.
-- ---------------------------------------------------------------------
alter table claim_action_history add constraint cah_reason_required_ck
    check (trim(reason) is not null
           or action_code not in ('RETURNED', 'DECLINED', 'DECIDED',
                                  'PAYMENT_FAILED', 'PAYMENT_ISSUE_RESOLVED'));

-- Statuses on an entry must be real statuses.
alter table claim_action_history add constraint cah_from_status_fk
    foreign key (from_status) references claim_status (status_code);
alter table claim_action_history add constraint cah_to_status_fk
    foreign key (to_status) references claim_status (status_code);

-- Reading one claim's history in order, and the audit log by date.
create index cah_claim_acted_ix on claim_action_history (claim_id, acted_at, history_id);
create index cah_acted_ix       on claim_action_history (acted_at);
drop index cah_claim_ix;

-- ---------------------------------------------------------------------
-- History cannot be deleted by TRUNCATE either: the row-level lock
-- trigger doesn't fire for it.
-- ---------------------------------------------------------------------
create or replace trigger claim_action_history_ddl_trg
    before truncate on schema
begin
    if ora_dict_obj_type = 'TABLE' and ora_dict_obj_name = 'CLAIM_ACTION_HISTORY' then
        raise_application_error(-20101, 'Claim history cannot be changed or deleted.');
    end if;
end;
/

-- ---------------------------------------------------------------------
-- Full action history, for authorized staff only (HR Benefits).
-- Returns no rows for anyone else, so a page that reads it can't show the
-- history even if its authorization scheme is missed.
--   action_label     - plain-English action
--   acted_as         - the role the person acted in for that step
--   actor_name       - who took the action
--   acted_at         - date and time it happened
--   reason           - why, where one applies
-- ---------------------------------------------------------------------
create or replace view claim_action_history_v as
select h.history_id,
       h.claim_id,
       e.sap_employee_no,
       e.first_name || ' ' || e.last_name                 as employee_name,
       s.school_name,
       c.term_name,
       h.action_code,
       case h.action_code
           when 'SUBMITTED'              then 'Submitted'
           when 'RESUBMITTED'            then 'Resubmitted after correction'
           when 'RETURNED'               then 'Returned for correction'
           when 'ENDORSED'               then 'Endorsed by manager'
           when 'DECLINED'               then 'Declined by manager'
           when 'DECIDED'                then case h.to_status
                                                  when 'DECLINED' then 'Denied by HR Benefits'
                                                  else 'Decided by HR Benefits'
                                              end
           when 'PAYMENT_CONFIRMED'      then 'Payment confirmed'
           when 'PAYMENT_FAILED'         then 'Payment failed'
           when 'PAYMENT_ISSUE_RESOLVED' then 'Payment issue resolved'
       end                                                  as action_label,
       case
           when h.action_code in ('SUBMITTED', 'RESUBMITTED')        then 'Employee'
           when h.action_code in ('ENDORSED', 'DECLINED')            then 'Manager'
           when h.action_code = 'RETURNED' and h.from_status = 'SUBMITTED' then 'Manager'
           when h.action_code in ('RETURNED', 'DECIDED')             then 'HR Benefits'
           when h.action_code like 'PAYMENT%'                        then 'Payroll'
       end                                                  as acted_as,
       h.actor_id,
       a.first_name || ' ' || a.last_name                 as actor_name,
       h.acted_at,
       h.from_status,
       fs.status_label                                      as from_status_label,
       h.to_status,
       ts.status_label                                      as to_status_label,
       h.reason
  from claim_action_history h
  join claim c              on c.claim_id     = h.claim_id
  join employee e           on e.employee_id  = c.employee_id
  join school s             on s.school_id    = c.school_id
  join employee a           on a.employee_id  = h.actor_id
  left join claim_status fs on fs.status_code = h.from_status
  left join claim_status ts on ts.status_code = h.to_status
 where (select claims_access.has_role('HR_BENEFITS') from dual) = 'Y';

commit;
