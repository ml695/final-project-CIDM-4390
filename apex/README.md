# apex

The Oracle APEX application, and the scripts that install its database objects and test data.

## Installing the database objects

APEX can't run scripts that include other files, so `install/` holds the `db/` scripts joined into single files, in the order a fresh install needs.

| File | What it does |
|---|---|
| `install/01_schema.sql` | Every table, lookup row, package, view and trigger (PBIs #1 to #7) |
| `install/02_test_data.sql` | Fictional test data: 6 employees, 6 claims in every stage, history, a payment issue |
| `install/install_all.sql` | `01` and `02` in one file |
| `install/03_verify.sql` | Checks that the install worked. Changes nothing |
| `install/99_uninstall.sql` | Drops every object, so you can install again. **Deletes all claim data** |

### Option A: SQL Workshop (one-time setup)

1. In APEX, go to **SQL Workshop → SQL Scripts → Upload**, and upload `install/install_all.sql` (or `01_schema.sql`, then `02_test_data.sql`).
2. Open the script and click **Run**, then **Run Now**.
3. On the results page, the summary should show no errors. Then upload and run `install/03_verify.sql`: no invalid objects, and row counts as listed in its comments.
4. Run the install scripts only once, in an empty schema:
   - `01_schema.sql` or `install_all.sql` run a second time fails, because the tables already exist.
   - `02_test_data.sql` run a second time adds duplicate claims.

   To start over, run `install/99_uninstall.sql`, then install again. `03_verify.sql` changes nothing and can be run as often as you like.

### Option B: Supporting Objects (installs with the app)

1. Go to **App Builder → the app → Supporting Objects → Installation Scripts → Create → Create from File**, and upload `install/01_schema.sql`. Add `install/02_test_data.sql` as a second script if you want the test data.
2. Under **Deinstallation Script**, upload `install/99_uninstall.sql`.
3. When the app is exported and imported into another workspace, APEX offers to run these scripts.

### Signing in as the test users

The test data links each employee to an APEX login through `employee.apex_username`: JREYES, CMORGAN (employees), MALVAREZ (manager), TBROOKS (HR Benefits), SOKAFOR (Payroll) and RCHEN (an employee with no manager). Create those users in your workspace, or point one at your own login to test that role:

```sql
update employee set apex_username = 'YOUR_USERNAME' where sap_employee_no = 'E2001'; -- HR Benefits
commit;
```

## Page queries

`queries/` holds the region sources, LOVs and page processes for each PBI. They are not install scripts: they use page items such as `:P10_CLAIM_ID`, which only work inside APEX pages. Paste each one into the region, LOV or process its comment names. The page numbers are placeholders.

## Changing the scripts

The files in `install/` (except `03_verify.sql` and `99_uninstall.sql`) and `queries/` are generated from `db/`. Don't edit them: change the script in `db/`, then rebuild from the repository root:

```powershell
powershell -ExecutionPolicy Bypass -File apex/build_install.ps1
```

## Exporting the app

To export it, go to App Builder → the app → Export/Import → Export:
- turn on **Split into Multiple Files**;
- under **Export As**, choose **Readable Format** if it's offered.

Unzip the export here, keeping `install/`, `queries/`, `build_install.ps1` and this README. Re-export and commit after every change you make in APEX.
