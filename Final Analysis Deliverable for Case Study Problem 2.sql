-- ==== SQL FILE FOR COMMURE CASE STUDY | PROBLEM 2 ==== --- 

-- DATA CLEANING AND WRANGLING ---
-- Aggregating the CPT codes to be the same format as the EHR data, to be at the level of the encounter. 
--- Creating EHR encounters table with DATE type (not STRING)
CREATE OR REPLACE TABLE problem2.EHR_ENCOUNTERS AS 
SELECT 
  UPPER(TRIM(`Patient Name`)) AS patientname_clean,
  UPPER(TRIM(`Provider Name`)) AS providername_clean,
  `Date of Service` AS date_clean,  -- Remove FORMAT_DATE to keep as DATE
  COUNT(*) AS procedure_count,
  CONCAT('{', STRING_AGG(`CPT Code`, ',' ORDER BY `CPT Code`), '}') AS cpt_codes
FROM problem2.EHR_DATA
GROUP BY 
  patientname_clean,
  providername_clean,
  date_clean;


-- Cleaning the DB Data 
CREATE TABLE problem2.DB_ENCOUNTERS AS
SELECT 
  UPPER(TRIM(`Patient Name`)) AS patientname_clean,
  UPPER(TRIM(`Provider Name`)) AS providername_clean,
  from_date_range AS date_of_service,
  cpt_codes
FROM problem2.DB_DATA;


-- Check EHR_ENCOUNTERS
SELECT column_name, data_type
FROM `problem2.INFORMATION_SCHEMA.COLUMNS`
WHERE table_name = 'EHR_ENCOUNTERS' AND column_name = 'date_clean';

-- Check DB_ENCOUNTERS
SELECT column_name, data_type
FROM `problem2.INFORMATION_SCHEMA.COLUMNS`
WHERE table_name = 'DB_ENCOUNTERS' AND column_name = 'date_of_service';

--- === FINDING THE MISSING ENCOUNTERS ==== ---- 
-- Compare the two datasets and identify which encounters from the Client EHR Closed Encounters file are not found in the Imported Closed Encounters file.
SELECT 
  e.patientname_clean,
  e.providername_clean,
  e.date_clean,
  e.cpt_codes
FROM `problem2.EHR_ENCOUNTERS` AS e 
LEFT JOIN `problem2.DB_ENCOUNTERS` AS d 
  ON e.patientname_clean = d.patientname_clean
  AND e.providername_clean = d.providername_clean
  AND e.date_clean = d.date_of_service
WHERE d.patientname_clean IS NULL
; 

-- Provide a list of these missing encounters in the form of the unique ID mentioned above (Patient Name, Date of Service, and Rendering Provider)
WITH missing_encounters AS 
(
  SELECT 
  e.patientname_clean,
  e.providername_clean,
  e.date_clean,
  e.cpt_codes
FROM `problem2.EHR_ENCOUNTERS` AS e 
LEFT JOIN `problem2.DB_ENCOUNTERS` AS d 
  ON e.patientname_clean = d.patientname_clean
  AND e.providername_clean = d.providername_clean
  AND e.date_clean = d.date_of_service
WHERE d.patientname_clean IS NULL
)
SELECT 
  ARRAY_TO_STRING([REPLACE(`patientname_clean`,' ',''),REPLACE(CAST(`date_clean` AS STRING),'-',''),REPLACE(`providername_clean`,' ','')],'_') AS unique_id ,-- code format:
  m.patientname_clean AS patient_name,
  m.providername_clean AS provider_name,
  m.date_clean AS date,
  m.cpt_codes AS cpt_codes
FROM missing_encounters AS m 
ORDER BY LENGTH(unique_id) ASC 
;

--- === ANALYZING MISSING AND IMPORTED ENCOUNTERS === ---- 
-- Were there individual providers who were exclusive to missed encounters? 
WITH provider_missing AS (
  SELECT 
    e.providername_clean,
    COUNT(*) AS missing_encounter_count
  FROM `problem2.EHR_ENCOUNTERS` AS e 
  LEFT JOIN `problem2.DB_ENCOUNTERS` AS d 
    ON e.providername_clean = d.providername_clean
    AND e.patientname_clean = d.patientname_clean
    AND e.date_clean = d.date_of_service
  WHERE d.providername_clean IS NULL
  GROUP BY e.providername_clean
),
provider_imported AS (
  SELECT 
    e.providername_clean,
    COUNT(*) AS imported_encounter_count
  FROM `problem2.EHR_ENCOUNTERS` AS e 
  INNER JOIN `problem2.DB_ENCOUNTERS` AS d 
    ON e.providername_clean = d.providername_clean
    AND e.patientname_clean = d.patientname_clean
    AND e.date_clean = d.date_of_service
  GROUP BY e.providername_clean
),
all_providers AS (
  SELECT DISTINCT providername_clean
  FROM `problem2.EHR_ENCOUNTERS`
)
SELECT 
  ap.providername_clean AS provider_name,
  IFNULL(pm.missing_encounter_count, 0) AS missing_encounters,
  IFNULL(pi.imported_encounter_count, 0) AS imported_encounters,
  IFNULL(pm.missing_encounter_count, 0) + IFNULL(pi.imported_encounter_count, 0) AS total_encounters,
  ROUND(SAFE_DIVIDE(
    IFNULL(pm.missing_encounter_count, 0) * 100.0,
    IFNULL(pm.missing_encounter_count, 0) + IFNULL(pi.imported_encounter_count, 0)
  ), 2) AS missing_rate_pct
FROM all_providers AS ap
LEFT JOIN provider_missing AS pm ON ap.providername_clean = pm.providername_clean
LEFT JOIN provider_imported AS pi ON ap.providername_clean = pi.providername_clean
WHERE IFNULL(pm.missing_encounter_count, 0) + IFNULL(pi.imported_encounter_count, 0) > 0  -- Filter out any zero totals
ORDER BY missing_rate_pct DESC, total_encounters DESC;

-- Filtering for the Missing Encounters WITHOUT Faulty Codes 
WITH missing AS (
  SELECT 
  e.patientname_clean,
  e.providername_clean,
  e.date_clean,
  e.cpt_codes
FROM `problem2.EHR_ENCOUNTERS` AS e 
LEFT JOIN `problem2.DB_ENCOUNTERS` AS d 
  ON e.patientname_clean = d.patientname_clean
  AND e.providername_clean = d.providername_clean
  AND e.date_clean = d.date_of_service
WHERE d.patientname_clean IS NULL
)
SELECT * 
FROM missing
WHERE 
  `cpt_codes` NOT LIKE '%sp%' -- filtering for sp 
  AND `cpt_codes` NOT LIKE '%SP%' -- filtering for sp 
  AND `cpt_codes` NOT LIKE '%TOS%'-- filtering for TOS115 
  AND `cpt_codes` NOT LIKE '%NORCM%'-- filtering for NORCM 
; 

-- Who are the distinct providers from these Non-Faulty Missing Encounters? 
WITH missing_nonfaulty AS
(
  WITH missing AS (
  SELECT 
  e.patientname_clean,
  e.providername_clean,
  e.date_clean,
  e.cpt_codes
FROM `problem2.EHR_ENCOUNTERS` AS e 
LEFT JOIN `problem2.DB_ENCOUNTERS` AS d 
  ON e.patientname_clean = d.patientname_clean
  AND e.providername_clean = d.providername_clean
  AND e.date_clean = d.date_of_service
WHERE d.patientname_clean IS NULL
)
SELECT * 
FROM missing
WHERE 
  `cpt_codes` NOT LIKE '%sp%' -- filtering for sp 
  AND `cpt_codes` NOT LIKE '%SP%' -- filtering for sp 
  AND `cpt_codes` NOT LIKE '%TOS%'-- filtering for TOS115 
  AND `cpt_codes` NOT LIKE '%NORCM%'-- filtering for NORCM 
)
SELECT DISTINCT providername_clean
FROM missing_nonfaulty
; 

-- Import Success Rate by Date

WITH date_stats AS (
  SELECT 
    e.date_clean,
    COUNT(*) AS total_encounters,
    COUNTIF(d.patientname_clean IS NULL) AS missing_encounters,
    COUNTIF(d.patientname_clean IS NOT NULL) AS imported_encounters
  FROM `problem2.EHR_ENCOUNTERS` AS e 
  LEFT JOIN `problem2.DB_ENCOUNTERS` AS d 
    ON e.patientname_clean = d.patientname_clean
    AND e.providername_clean = d.providername_clean
    AND e.date_clean = d.date_of_service
  GROUP BY e.date_clean
)
SELECT 
  date_clean,
  FORMAT_DATE('%A', date_clean) AS day_of_week,
  total_encounters,
  imported_encounters,
  missing_encounters,
  ROUND(imported_encounters * 100.0 / total_encounters, 2) AS import_success_rate_pct,
  CASE 
    WHEN imported_encounters = 0 THEN 'Complete Failure'
    WHEN missing_encounters = 0 THEN 'Perfect Import'
    WHEN imported_encounters * 100.0 / total_encounters < 50 THEN 'Mostly Failed'
    WHEN imported_encounters * 100.0 / total_encounters < 95 THEN 'Partial Success'
    ELSE 'Mostly Successful'
  END AS status
FROM date_stats
ORDER BY import_success_rate_pct ASC, missing_encounters DESC;

-- Finding patients with dual providers in missing encounters 

WITH missing_encounters AS (
  SELECT 
    e.patientname_clean,
    e.providername_clean,
    e.date_clean,
    e.cpt_codes
  FROM `problem2.EHR_ENCOUNTERS` AS e 
  LEFT JOIN `problem2.DB_ENCOUNTERS` AS d 
    ON e.patientname_clean = d.patientname_clean
    AND e.providername_clean = d.providername_clean
    AND e.date_clean = d.date_of_service
  WHERE d.patientname_clean IS NULL
),
patient_provider_counts AS (
  SELECT 
    patientname_clean,
    COUNT(DISTINCT providername_clean) AS num_providers,
    COUNT(*) AS total_missing_encounters,
    STRING_AGG(DISTINCT providername_clean, ', ' ORDER BY providername_clean) AS providers_list
  FROM missing_encounters
  GROUP BY patientname_clean
)
SELECT 
  patientname_clean AS patient_name,
  num_providers AS number_of_different_providers,
  total_missing_encounters,
  providers_list
FROM patient_provider_counts
WHERE num_providers > 1  -- Only patients with missing encounters from 2+ providers
ORDER BY num_providers DESC, total_missing_encounters DESC;

-- For patients with multiple providers, how was the import rate? 
WITH patient_provider_status AS (
  SELECT 
    e.patientname_clean,
    e.providername_clean,
    COUNTIF(d.patientname_clean IS NULL) AS missing_encounters,
    COUNTIF(d.patientname_clean IS NOT NULL) AS imported_encounters
  FROM `problem2.EHR_ENCOUNTERS` AS e 
  LEFT JOIN `problem2.DB_ENCOUNTERS` AS d 
    ON e.patientname_clean = d.patientname_clean
    AND e.providername_clean = d.providername_clean
    AND e.date_clean = d.date_of_service
  GROUP BY e.patientname_clean, e.providername_clean
),
patients_with_split AS (
  SELECT 
    patientname_clean,
    COUNT(*) AS total_providers,
    COUNTIF(missing_encounters > 0) AS providers_with_missing,
    COUNTIF(imported_encounters > 0) AS providers_with_imported
  FROM patient_provider_status
  GROUP BY patientname_clean
  HAVING COUNTIF(missing_encounters > 0) > 0 
     AND COUNTIF(imported_encounters > 0) > 0  -- Patient has BOTH missing and imported
)
SELECT 
  ps.patientname_clean AS patient_name,
  ps.providername_clean AS provider_name,
  ps.missing_encounters,
  ps.imported_encounters,
  ps.missing_encounters + ps.imported_encounters AS total_encounters,
  CASE 
    WHEN ps.missing_encounters > 0 AND ps.imported_encounters = 0 THEN 'All Missing'
    WHEN ps.missing_encounters = 0 AND ps.imported_encounters > 0 THEN 'All Imported'
    ELSE 'Partial'
  END AS status
FROM patient_provider_status ps
INNER JOIN patients_with_split pws ON ps.patientname_clean = pws.patientname_clean
ORDER BY ps.patientname_clean, status, ps.providername_clean;

