CREATE DATABASE healthcare_reconciliation;

USE healthcare_reconciliation;

CREATE TABLE ehr_billing_clean (
    Encounter_ID VARCHAR(50),
    Patient_Token VARCHAR(50),
    Service_Date DATE,
    Department VARCHAR(100),
    Provider_ID VARCHAR(50),
    CPT_Code INT,
    Procedure_Description VARCHAR(255),
    Payer_Name VARCHAR(100),
    Billed_Amount DECIMAL(10,2),
    Expected_Allowed_Amount DECIMAL(10,2),
    EHR_Claim_Status VARCHAR(50)
);

CREATE TABLE payer_remittance_clean (
    Remittance_ID VARCHAR(50),
    Encounter_ID VARCHAR(50),
    Payment_Date DATE,
    Payer_Name VARCHAR(100),
    Insurance_Paid_Amount DECIMAL(10,2),
    Patient_Paid_Amount DECIMAL(10,2),
    Total_Paid_Amount DECIMAL(10,2),
    Contractual_Adjustment_Amount DECIMAL(10,2),
    Adjustment_Reason_Code VARCHAR(100),
    Posting_Status VARCHAR(50)
);

select count(*) from ehr_billing_clean;

select count(*) from payer_remittance_clean;

# verify data

select *
from ehr_billing_clean
limit 5;

select *
from payer_remittance_clean
limit 5;

#total revenue

select
      sum(Billed_Amount) as Total_Billed,
      sum(Expected_Allowed_Amount) as Total_Expected_Revenue
from ehr_billing_clean;

# TOTAL PAYMENTS(PAYER)

select
  sum(Insurance_Paid_Amount) as Insurance_Paid,
  sum(Patient_Paid_Amount) as Patient_Paid,
  sum(Total_Paid_Amount) as total_collected,
  sum(Contractual_Adjustment_Amount) as Total_Adjustment
from payer_remittance_clean;

select 
  count(*) as invalid_payment_records
from payer_remittance_clean
where round(Insurance_Paid_Amount + Patient_Paid_Amount,2)
      <> round(Total_Paid_Amount,2); # so here is no no error that means all payment calculations are correct

# Payment by Payer

select
  payer_name,
  sum(Total_Paid_Amount) as Total_Paid
from payer_remittance_clean
group by Payer_Name
order by Total_Paid desc;

# Adjustment by payer

select
  payer_name,
  sum(Contractual_Adjustment_Amount) as Total_Adjustment
from payer_remittance_clean
group by Payer_Name
order by Total_Adjustment desc;

# Reconciliation

SELECT
    e.Encounter_ID,
    e.Expected_Allowed_Amount,
    p.Total_Paid_Amount,
    p.Contractual_Adjustment_Amount,

    (p.Total_Paid_Amount + p.Contractual_Adjustment_Amount) 
        AS Total_Reconciled_Amount,

    ROUND(
        e.Expected_Allowed_Amount -
        (p.Total_Paid_Amount + p.Contractual_Adjustment_Amount),
        2
    ) AS Variance

FROM ehr_billing_clean e
LEFT JOIN payer_remittance_clean p
ON e.Encounter_ID = p.Encounter_ID
LIMIT 20;

select
  e.Encounter_ID,
  e.Billed_Amount,
  e.Expected_Allowed_Amount,
  p.Total_Paid_Amount,
  round(
        Expected_Allowed_Amount - Total_Paid_Amount, 2
        ) as Payment_Variance
from ehr_billing_clean e
left join payer_remittance_clean p
on e.Encounter_ID = p.Encounter_ID
limit 20;

SELECT
    e.Encounter_ID,
    e.Billed_Amount,
    e.Expected_Allowed_Amount,
    p.Total_Paid_Amount,

    ROUND(
        e.Expected_Allowed_Amount - p.Total_Paid_Amount,
        2
    ) AS Payment_Variance,

    CASE
        WHEN p.Total_Paid_Amount IS NULL THEN 'Missing Payment'

        WHEN ABS(e.Expected_Allowed_Amount - p.Total_Paid_Amount) < 0.01
            THEN 'Fully Paid'

        WHEN e.Expected_Allowed_Amount > p.Total_Paid_Amount
            THEN 'Underpaid'

        ELSE 'Overpaid'
    END AS Reconciliation_Status

FROM ehr_billing_clean e
LEFT JOIN payer_remittance_clean p
ON e.Encounter_ID = p.Encounter_ID;


SELECT
    CASE
        WHEN p.Total_Paid_Amount IS NULL THEN 'Missing Payment'
        WHEN ABS(e.Expected_Allowed_Amount - p.Total_Paid_Amount) < 0.01 THEN 'Fully Paid'
        WHEN e.Expected_Allowed_Amount > p.Total_Paid_Amount THEN 'Underpaid'
        ELSE 'Overpaid'
    END AS Reconciliation_Status,
    COUNT(*) AS Claim_Count
FROM ehr_billing_clean e
LEFT JOIN payer_remittance_clean p
ON e.Encounter_ID = p.Encounter_ID
GROUP BY Reconciliation_Status;

SELECT
    COUNT(*) AS Underpaid_Claims,
    ROUND(SUM(e.Expected_Allowed_Amount - p.Total_Paid_Amount),2) AS Total_Underpaid_Amount,
    ROUND(AVG(e.Expected_Allowed_Amount - p.Total_Paid_Amount),2) AS Average_Underpayment
FROM ehr_billing_clean e
JOIN payer_remittance_clean p
ON e.Encounter_ID = p.Encounter_ID
WHERE e.Expected_Allowed_Amount > p.Total_Paid_Amount;

select
  e.Payer_Name,
  count(*) as Underpaid_Amount,
  round(sum(e.Expected_Allowed_Amount - p.Total_Paid_Amount), 2) as Total_Underpaid_Amount
from ehr_billing_clean e
join payer_remittance_clean p 
on e.Encounter_ID = p.Encounter_ID
where round(e.Expected_Allowed_Amount - p.Total_Paid_Amount,2) > 0
group by e.Payer_Name
order by Total_Underpaid_Amount desc;

# underpayment by department

select
  e.Department,
  count(*) as Underpaid_Claim,
  round(sum(e.Expected_Allowed_Amount - p.Total_Paid_Amount),2) as Total_Underpaid_Amount
from ehr_billing_clean e 
join payer_remittance_clean p 
on e.Encounter_ID = p.Encounter_ID
where round(e.Expected_Allowed_Amount - p.Total_Paid_Amount,2)> 0
group by e.Department
order by Total_Underpaid_Amount desc;

SELECT
    e.Payer_Name,
    COUNT(*) AS Missing_Payment_Claims,
    ROUND(SUM(e.Expected_Allowed_Amount),2) AS Expected_Missing_Revenue
FROM ehr_billing_clean e
LEFT JOIN payer_remittance_clean p
ON e.Encounter_ID = p.Encounter_ID
WHERE p.Total_Paid_Amount IS NULL
GROUP BY e.Payer_Name
ORDER BY Expected_Missing_Revenue DESC;


SELECT
    COUNT(*) AS Missing_Payment_Count,
    ROUND(SUM(e.Expected_Allowed_Amount),2) AS Total_Missing_Revenue
FROM ehr_billing_clean e
LEFT JOIN payer_remittance_clean p
ON e.Encounter_ID = p.Encounter_ID
WHERE p.Total_Paid_Amount IS NULL;

# top 10 missing payment claim

select
  e.Encounter_ID,
  e.Payer_Name,
  e.Department,
  e.Expected_Allowed_Amount
from ehr_billing_clean e 
left join payer_remittance_clean p 
on e.Encounter_ID = p.Encounter_ID
where p.Total_Paid_Amount is null
order by e.Expected_Allowed_Amount desc
limit 10;

# top 10 underpaid claims 

SELECT
    e.Encounter_ID,
    e.Payer_Name,
    e.Department,
    e.Expected_Allowed_Amount,
    p.Total_Paid_Amount,
    ROUND(
        e.Expected_Allowed_Amount - p.Total_Paid_Amount,
        2
    ) AS Underpayment_Amount

FROM ehr_billing_clean e
JOIN payer_remittance_clean p
ON e.Encounter_ID = p.Encounter_ID

WHERE ROUND(
    e.Expected_Allowed_Amount - p.Total_Paid_Amount,
    2
) > 0

ORDER BY Underpayment_Amount DESC

LIMIT 10;

SELECT
    e.Encounter_ID,
    e.Department,
    e.Payer_Name,
    e.Expected_Allowed_Amount,
    p.Total_Paid_Amount,

    CASE
        WHEN p.Encounter_ID IS NULL
            THEN 'Missing Payment'

        WHEN ABS(e.Expected_Allowed_Amount - p.Total_Paid_Amount) < 0.01
            THEN 'Fully Paid'

        WHEN e.Expected_Allowed_Amount > p.Total_Paid_Amount
            THEN 'Underpaid'

        WHEN e.Expected_Allowed_Amount < p.Total_Paid_Amount
            THEN 'Overpaid'

    END AS Reconciliation_Status

FROM ehr_billing_clean e

LEFT JOIN payer_remittance_clean p
ON e.Encounter_ID = p.Encounter_ID;

