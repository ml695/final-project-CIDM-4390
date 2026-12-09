-- =====================================================================
-- PBI #5: Role-Based Access to Claims
-- Program roles, plus the claim columns Payroll needs to reconcile.
--
-- Run order:
--   1. db/tables/01_claim_tables.sql, 02_manager_review.sql (PBI #1, #2)
--   2. this script
--   3. db/packages/claims_access.pks, then claims_access.pkb
--   4. db/tables/04_secure_views.sql
--
-- How each role is decided:
--   Employee    - the APEX login is linked to an employee row
--                 (employee.apex_username).
--   Manager     - derived, never assigned: the employee has direct reports,
--                 and sees a claim only while it is assigned to them.
--   HR Benefits - a row in employee_role.
--   Payroll     - a row in employee_role.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Roles that are granted, not derived.
-- ---------------------------------------------------------------------
create table app_role (
    role_code   varchar2(30)  constraint app_role_pk primary key,
    role_label  varchar2(60)  not null
);

insert into app_role (role_code, role_label) values ('HR_BENEFITS', 'HR Benefits');
insert into app_role (role_code, role_label) values ('PAYROLL',     'Payroll');

-- Who holds each granted role. One person can hold both.
create table employee_role (
    employee_id  number        not null
                               constraint employee_role_employee_fk references employee (employee_id),
    role_code    varchar2(30)  not null
                               constraint employee_role_role_fk references app_role (role_code),
    granted_at   timestamp     default systimestamp not null,
    constraint employee_role_pk primary key (employee_id, role_code)
);

create index employee_role_role_ix on employee_role (role_code);

-- ---------------------------------------------------------------------
-- What Payroll reconciles. PBI #3 sets approved_amount and moves the claim
-- to APPROVED; PBI #4 records the payment and moves it to PAID.
-- They are added here so the Payroll view has something to show and the
-- decision guard has something to protect.
-- ---------------------------------------------------------------------
insert into claim_status (status_code, status_label, sort_order) values ('APPROVED', 'Approved - Awaiting Payment', 50);
insert into claim_status (status_code, status_label, sort_order) values ('PAID',     'Paid',                        60);

alter table claim add (
    approved_amount    number(10, 2)  constraint claim_approved_amount_ck check (approved_amount >= 0),
    paid_amount        number(10, 2)  constraint claim_paid_amount_ck     check (paid_amount >= 0),
    paid_on            date,
    payment_reference  varchar2(60)
);

commit;
