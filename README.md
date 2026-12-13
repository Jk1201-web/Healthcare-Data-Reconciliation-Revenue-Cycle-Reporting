# Healthcare Data Reconciliation, Revenue Cycle & Reporting Analytics

An end-to-end personal portfolio project that simulates a **Revenue Cycle Management (RCM)** workflow. It reconciles encounter-level billing data from an EHR system against payer remittance (payment) data to surface payment gaps, variances, and reconciliation exceptions, then reports the results in an interactive Tableau dashboard.

> **Note:** This is a portfolio project built on a simulated dataset. It is not based on real patient data or a real employer's systems. Patient identifiers are tokenized.

**Live Dashboard:** [View on Tableau Public](https://public.tableau.com/app/profile/jijau.khandale/viz/Book1_17969023912960/Dashboard1)

---

## Table of Contents

- [Project Objective](#project-objective)
- [Business Problem](#business-problem)
- [Data Pipeline](#data-pipeline)
- [Technologies Used](#technologies-used)
- [Dataset Description](#dataset-description)
- [Data Cleaning Process](#data-cleaning-process)
- [SQL Analysis](#sql-analysis)
- [Business Analysis Performed](#business-analysis-performed)
- [Dashboard Insights](#dashboard-insights)
- [Screenshots](#screenshots)
- [Repository Structure](#repository-structure)
- [Key Learning Outcomes](#key-learning-outcomes)
- [Future Improvements](#future-improvements)
- [Author](#author)

---

## Project Objective

Build a reproducible analytics pipeline that:

1. Ingests raw EHR billing and payer remittance files.
2. Cleans and validates the data with Python (Pandas).
3. Loads the validated data into a MySQL relational database.
4. Reconciles billed amounts against payments using a SQL view.
5. Presents revenue cycle KPIs and exceptions in a Tableau dashboard.

## Business Problem

Healthcare organizations bill payers for services, but what the payer actually pays often differs from what was billed or expected. Payments can be missing, delayed, underpaid, denied, duplicated, or posted against the wrong claim. Without reconciliation, revenue leakage goes unnoticed and billing teams lack visibility into where to follow up.

This project answers questions such as:

- How much was billed versus how much was actually collected?
- Which departments and payers have the weakest collection performance?
- Which claims are still pending, denied, or underpaid?
- Which payments could not be matched to an encounter (unapplied cash)?

---

## Data Pipeline

```
Raw Files
   ↓
Python ETL
   ↓
Clean Data
   ↓
MySQL Database
   ↓
SQL View
   ↓
Tableau Dashboard
```

**Workflow:** Raw Healthcare Data (CSV/Excel) → Python ETL (Pandas) → Data Cleaning & Validation → MySQL → SQL Reporting View (`vw_healthcare_reconciliation`) → Tableau Dashboard

---

## Technologies Used

| Area | Tools |
|---|---|
| Data processing | Python (Pandas, NumPy), Jupyter Notebook |
| Database | MySQL |
| Querying | SQL (joins, aggregations, views, data validation) |
| Visualization | Tableau Public |
| Supporting | Excel / CSV |

---

## Dataset Description

### 1. EHR Billing Data (`ehr_billing_clean.csv`)
Encounter-level billing records. **1,300 rows after cleaning.**

| Column | Description |
|---|---|
| `Encounter_ID` | Unique encounter identifier (join key) |
| `Patient_Token` | Tokenized patient identifier |
| `Service_Date` | Date of service |
| `Department` | Clinical department |
| `Provider_ID` | Rendering provider |
| `CPT_Code` | Procedure code |
| `Procedure_Description` | Description of the procedure |
| `Payer_Name` | Insurance payer (or Self-Pay) |
| `Billed_Amount` | Amount billed |
| `Expected_Allowed_Amount` | Contracted/expected allowed amount |
| `EHR_Claim_Status` | Claim status in the EHR (e.g., Billed, Pending Payer) |

### 2. Payer Remittance Data (`payer_remittance_clean.csv`)
Payment and adjustment records from payers. **1,175 rows after cleaning.**

| Column | Description |
|---|---|
| `Remittance_ID` | Unique remittance identifier |
| `Encounter_ID` | Links the payment to an encounter |
| `Payment_Date` | Date payment was issued |
| `Payer_Name` | Paying insurer |
| `Insurance_Paid_Amount` | Amount paid by the payer |
| `Patient_Paid_Amount` | Patient responsibility paid |
| `Total_Paid_Amount` | Insurance + patient payment |
| `Contractual_Adjustment_Amount` | Contractual write-off |
| `Adjustment_Reason_Code` | Adjustment / denial reason (CARC-style codes) |
| `Posting_Status` | Posted, Posted - Exception, Denied - Action Required, Unapplied Cash |

---

## Data Cleaning Process

All cleaning is done in `python/ETL_Data_Cleaning.ipynb` using Pandas.

| Step | What was done |
|---|---|
| **Load raw files** | Read the raw EHR billing and payer remittance CSVs into DataFrames. |
| **Inspect structure** | Reviewed shape, columns, and data types with `.shape`, `.info()`, and `.head()`. |
| **Missing values** | Checked non-null counts across all columns for both datasets; no missing values were found in the key fields. |
| **Duplicate detection (EHR)** | Found 15 duplicated `Encounter_ID` values; reviewed them and removed exact duplicate rows, **1,315 → 1,300 rows**. |
| **Duplicate detection (Payer)** | Found 36 repeated `Encounter_ID` values; these were flagged in `Adjustment_Reason_Code` as duplicate payments and were removed, **1,211 → 1,175 rows**. Each encounter now has at most one remittance record. |
| **Data type conversion** | Converted date columns from text to `datetime`. |
| **Date standardization** | Raw dates arrived in day-first formats (`Service_Date` parsed with `dayfirst=True`, `Payment_Date` with `%d-%m-%Y`) and were standardized to `YYYY-MM-DD`. |
| **Validation rules** | (1) `Insurance_Paid_Amount + Patient_Paid_Amount = Total_Paid_Amount` (rounded to 2 decimals, 0 mismatches after rounding); (2) reviewed whether `Expected_Allowed_Amount` exceeds `Billed_Amount`; (3) confirmed no remaining duplicate keys. |
| **Save cleaned data** | Exported `ehr_billing_clean.csv` and `payer_remittance_clean.csv` for loading into MySQL. |

The notebook also calculates preliminary revenue cycle KPIs in Pandas (total billed, total expected allowed, contractual adjustment, allowed rate, and revenue by department and payer) before the analysis moves into SQL.

---

## SQL Analysis

### Database Setup
- Created MySQL tables for the cleaned EHR billing data and payer remittance data (`sql/table_creation.sql`).
- Loaded the validated datasets into the relational database.
- Wrote analysis queries for reconciliation (`sql/analysis_queries.sql`).

### Reporting View: `vw_healthcare_reconciliation`

The view joins EHR billing and payer remittance data on `Encounter_ID` and calculates:

- **Payment Variance:** difference between the expected allowed amount and the total paid amount
- **Paid vs Billed Amount:** how much of the billed amount was actually collected
- **Claim Posting Status:** the payer's posting status for each encounter

A `LEFT JOIN` from EHR to remittance keeps encounters that have not yet received any payment, so they appear as open items rather than disappearing from the report.

Simplified example of the logic (see `sql/reconciliation_view.sql` for the full version):

```sql
CREATE OR REPLACE VIEW vw_healthcare_reconciliation AS
SELECT
    e.Encounter_ID,
    e.Service_Date,
    e.Department,
    e.Payer_Name,
    e.Billed_Amount,
    e.Expected_Allowed_Amount,
    e.EHR_Claim_Status,
    COALESCE(r.Total_Paid_Amount, 0)                            AS Total_Paid_Amount,
    COALESCE(r.Total_Paid_Amount, 0) - e.Expected_Allowed_Amount AS Payment_Variance,
    ROUND(COALESCE(r.Total_Paid_Amount, 0) / e.Billed_Amount * 100, 2) AS Paid_vs_Billed_Pct,
    r.Payment_Date,
    COALESCE(r.Posting_Status, 'No Payment Received')           AS Posting_Status
FROM ehr_billing e
LEFT JOIN payer_remittance r
       ON e.Encounter_ID = r.Encounter_ID;
```

---

## Business Analysis Performed

- **Total billed revenue analysis**
- **Total payment received analysis**
- **Collection rate calculation** (total paid ÷ total billed)
- **Payment variance analysis** (paid vs expected allowed)
- **Department revenue performance**
- **Payer performance analysis**
- **Posted vs Pending claims**
- **Unapplied cash / reconciliation exceptions** (payments with no matching encounter)

---

## Dashboard Insights

**Tableau Public:** [Open the dashboard](https://public.tableau.com/app/profile/jijau.khandale/viz/Book1_17969023912960/Dashboard1)

### KPI Cards
- Total Encounters
- Total Billed Amount
- Total Paid Amount
- Collection Rate
- Payment Variance

### Visualizations
- **Revenue by Department**
- **Revenue by Payer**
- **Payment Trend** (over time)
- **Claim Status Analysis**
- **Payment Variance Analysis**

### Example Findings from the Data

These are observations from the cleaned dataset. Your dashboard figures may differ slightly depending on how the view treats unmatched payments, so confirm them against the final dashboard before publishing.

- Of the 1,300 billed encounters, **157 have no payment on file**, of which 63 are marked *Pending Payer* in the EHR.
- The remittance file contains **108 "Posted - Exception"** records (underpaid versus fee schedule) and **44 denials requiring action**.
- **32 remittance records do not match any EHR encounter**, including 14 flagged as *Unapplied Cash*. These are reconciliation exceptions that need investigation.
- Collection rates against billed amounts vary across payers and departments, which helps prioritize follow-up.

---

## Screenshots

> Add dashboard screenshots to `tableau/dashboard_screenshots/` and link them here.

```markdown
![Dashboard Overview](tableau/dashboard_screenshots/dashboard_overview.png)
![Revenue by Department](tableau/dashboard_screenshots/revenue_by_department.png)
![Payment Variance Analysis](tableau/dashboard_screenshots/payment_variance.png)
```

---

## Repository Structure

```
Healthcare-Data-Reconciliation-Analytics/
│
├── data/
│   ├── raw/
│   └── cleaned/
│
├── python/
│   └── ETL_Data_Cleaning.ipynb
│
├── sql/
│   ├── table_creation.sql
│   ├── analysis_queries.sql
│   └── reconciliation_view.sql
│
├── tableau/
│   └── dashboard_screenshots/
│
└── README.md
```

---

## Key Learning Outcomes

- Healthcare revenue cycle analytics (billing, remittance, adjustments, denials)
- Data cleaning and validation with Pandas
- ETL pipeline development
- SQL data modeling and reporting views
- Business KPI reporting
- Dashboard development in Tableau

---

## Future Improvements

- Automate the pipeline with a scheduled Python script instead of a manual notebook run
- Load data into MySQL directly from Python using SQLAlchemy
- Add a claim aging analysis (days outstanding by bucket)
- Add denial reason analysis with root-cause categories
- Add a reconciliation exceptions drill-down in Tableau
- Add automated data quality checks and logging

---

## Author

**Jijau Khandale**
Aspiring Data Analyst | Healthcare Data Analytics

- Tableau Public: [Profile](https://public.tableau.com/app/profile/jijau.khandale)
- GitHub: *add your link*
- LinkedIn: *add your link*
