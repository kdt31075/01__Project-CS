/* F-03-Clean_up and Merge_full
   2026-01-11  Update  2026-02-15
   ALL KBO TABLES MUST BE AVAILABLE IN DATABASE
*/



-- 1.   INITIALISATIE *************************************************************
-- 1.A  Memory management ---------------------------------------------------------
SET memory_limit = '10GiB';
SET threads = 8;
SET temp_directory = 'D:\Documents\09__Diversen\_93  DuckDB\Temp_dir'; 
-- check
-- SELECT * FROM duckdb_settings();
--

-- 1.B  Extensies -----------------------------------------------------------------

-- Stap 1: Voorbereiding (extensies laden)
INSTALL icu;
LOAD icu;


-- 1.B  Setup Logging  ------------------------------------------------------------
/*
DROP TABLE IF EXISTS counter;
CREATE TABLE IF NOT EXISTS counter (
    Ent_T INTEGER, Ent_U INTEGER,
    Est_T INTEGER, Est_U INTEGER,
    Den_T INTEGER, Den_U INTEGER,
    Adr_T INTEGER, Adr_U INTEGER,
    Act_T INTEGER, Act_U INTEGER,
    Lnk_T INTEGER, Lnk_U INTEGER,
    Mas_T INTEGER, Mas_U INTEGER,
    TimeStamp TIMESTAMP, Comment VARCHAR
);
*/


-- 2.  DATA LOADING -----------------------------------------------------------
-- Enterprise
CREATE OR REPLACE
TABLE enterprise AS
FROM
READ_PARQUET('D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.01__Raw Data\KBO_parquet\2020-12\enterprise.parquet');

-- Establishment
CREATE OR REPLACE
TABLE establishment AS
FROM
READ_PARQUET('D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.01__Raw Data\KBO_parquet\2020-12\establishment.parquet');

-- Denomination
CREATE OR REPLACE
TABLE denomination AS
FROM
READ_PARQUET('D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.01__Raw Data\KBO_parquet\2020-12\denomination.parquet');

-- Activity
CREATE OR REPLACE
TABLE activity AS
FROM
READ_PARQUET('D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.01__Raw Data\KBO_parquet\2020-12\activity.parquet');

-- Address 
CREATE OR REPLACE
TABLE address AS
FROM
READ_PARQUET('D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.01__Raw Data\KBO_parquet\2020-12\address.parquet');



/*
-- Create empty master
CREATE  OR REPLACE TABLE kbo_full (EntityNumber INTEGER);
CREATE  OR REPLACE TABLE linker (Enter INTEGER);
-- Create VIEW
CREATE OR REPLACE VIEW vStatistics AS
SELECT 
    (SELECT COUNT(*) FROM enterprise) AS Ent_T, (SELECT COUNT(DISTINCT EnterpriseNumber) FROM enterprise) AS Ent_U,
    (SELECT COUNT(*) FROM establishment) AS Est_T, (SELECT COUNT(DISTINCT EnterpriseNumber) FROM establishment) AS Est_U,
    (SELECT COUNT(*) FROM denomination) AS Den_T, (SELECT COUNT(DISTINCT EntityNumber) FROM denomination) AS Den_U,
    (SELECT COUNT(*) FROM address) AS Adr_T, (SELECT COUNT(DISTINCT EntityNumber) FROM address) AS Adr_U,
    (SELECT COUNT(*) FROM activity) AS Act_T, (SELECT COUNT(DISTINCT EntityNumber) FROM activity) AS Act_U,
    (SELECT COUNT(*) FROM linker) AS Lnk_T, (SELECT COUNT(DISTINCT Enter) FROM linker) AS Lnk_U,
    (SELECT COUNT(*) FROM kbo_full) AS KBO_T, (SELECT COUNT(DISTINCT EntityNumber) FROM kbo_full) AS KBO_U,
    now() AS TimeStamp;

INSERT INTO counter SELECT *, 'Na importeren bronbestanden' FROM vStatistics;
*/


/*  Linker bevat veel Enter(priseNumbers) die meermaals voorkomen (vaak overheid)
--  Test
	SELECT * FROM 
	  (SELECT *, COUNT(*) OVER (PARTITION BY Enter) as N
	  FROM linker l)
	WHERE N > 1
	ORDER BY Enter;
*/	

-- Create Linker

DROP TABLE IF EXISTS linker;
CREATE TABLE linker AS
SELECT 
	en.EnterpriseNumber as Enter,
	es.EstablishmentNumber as Estab,
	COALESCE (es.EstablishmentNumber, en.EnterpriseNumber) as Link
FROM enterprise en
LEFT JOIN establishment es
ON en.EnterpriseNumber = es.EnterpriseNumber
QUALIFY ROW_NUMBER() OVER (PARTITION BY Enter 
    				 ORDER BY Link ASC) = 1;


-- SELECT COUNT(*) FROM linker;  -- 1.820.068 // 2026-02-16  13:40
-- INSERT INTO counter SELECT *, 'Retain only 1 entry in Linker' FROM vStatistics;



-- 3. --- MODIFY SCHEMAS & CLEAN-UP ===========================================
-- 3.1    ENTERPRISE ----------------------------------------------------------
-- 3.1.1  estab_count toevoegen -----------------------------------------------

ALTER TABLE enterprise ADD COLUMN Estab_count INTEGER;

UPDATE enterprise e
SET Estab_count = sub.total
FROM (
    SELECT EnterpriseNumber, COUNT(EstablishmentNumber) AS total
    FROM establishment
    GROUP BY EnterpriseNumber
) AS sub
WHERE e.EnterpriseNumber = sub.EnterpriseNumber;


-- 3.1.2  Leeftijdscategorie toevoegen ----------------------------------------
-- Modify Type for StartDate
ALTER TABLE enterprise ALTER COLUMN StartDate
SET DATA TYPE DATE
USING DATE(StartDate);

-- Leeftijdscategorie toevoegen
-- ALTER TABLE enterprise ADD COLUMN Leeftijdscat INTEGER;
-- UPDATE enterprise

DROP TABLE IF EXISTS tmp; 
CREATE TABLE tmp AS
SELECT  *, 
	CASE
		WHEN StartDate = DATE '1800-01-01' AND JuridicalSituation <> '000' THEN NULL
	    WHEN DATEDIFF('year', StartDate, DATE '2020-12-31') <= 2 THEN 1
	    WHEN DATEDIFF('year', StartDate, DATE '2020-12-31') BETWEEN 3 AND 5 THEN 2
	    WHEN DATEDIFF('year', StartDate, DATE '2020-12-31') BETWEEN 6 AND 10 THEN 3
	    WHEN DATEDIFF('year', StartDate, DATE '2020-12-31') BETWEEN 11 AND 20 THEN 4
	    WHEN DATEDIFF('year', StartDate, DATE '2020-12-31') BETWEEN 21 AND 50 THEN 5
	    WHEN DATEDIFF('year', StartDate, DATE '2020-12-31') > 50 THEN 6
	END AS Leeftijdscat   
FROM enterprise en; 

DROP TABLE enterprise;
ALTER TABLE tmp RENAME TO enterprise;


-- 3.1.3  Rechtsvorm  ---------------------------------------------------------
DROP TABLE IF EXISTS tmp; 
CREATE TABLE tmp AS
SELECT	* ,
	CASE
	    WHEN TypeOfEnterprise = 1 THEN '1-NP'  -- Eerst checken op type 1 (natuurlijke persoon)
	    WHEN JuridicalForm = NULL THEN NULL
	    WHEN JuridicalForm IN ['001', '006', '007', '008', '009', '016', '106', '107', '108', '109', '116', '206', '208', '506', '508', '606', '608', '706', '716'] THEN '8-COOP'
	    WHEN JuridicalForm IN ['012', '013', '212', '213', '512', '513', '612', '617'] THEN '7-COMM'
	    WHEN JuridicalForm IN ['014', '114', '214', '514', '614'] THEN '7-NV'
	    WHEN JuridicalForm IN ['010', '015', '215', '510', '515', '610', '616'] THEN '6-BV'
	    WHEN JuridicalForm IN ['011', '211', '511'] THEN '4-VOF'
	    WHEN JuridicalForm IN ['017', '020', '021', '023', '070', '117', '121', '123', '125', '325', '415', '416', '417', '420', '721', '722', '723'] THEN '5-VER'
	    WHEN JuridicalForm IN ['030', '040', '051', '060', '065', '200', '225', '651', '701', '702', '703', '704', '724', '790'] THEN '2-And1'
	    ELSE '3-And2' 
	END AS Rechtsvorm
FROM enterprise en;

DROP TABLE enterprise;
ALTER TABLE tmp RENAME TO enterprise;


--SELECT COUNT(*) FROM enterprise; -- 1.828.730 // 2026-01-18  19:21


-- 3.1.4  JurSitCode (Code juridische situatie)  ------------------------------
DROP TABLE IF EXISTS tmp; 
CREATE TABLE tmp AS
SELECT
	en.*,
	CAST(JuridicalSituation AS INTEGER) AS nJuridicalSituation,
	CASE
		WHEN StartDate = DATE '1800-01-01' AND JuridicalSituation <> '000' THEN NULL
	    WHEN nJuridicalSituation <= 3 THEN 1
	    WHEN nJuridicalSituation BETWEEN 10 AND 29 THEN 2
	    WHEN nJuridicalSituation BETWEEN 30 AND 47 THEN 3
	    WHEN nJuridicalSituation BETWEEN 48 AND 53 THEN 4
	    WHEN nJuridicalSituation BETWEEN 91 AND 92 THEN 5
	    ELSE 6 
	END   AS JurSitCode
FROM enterprise en; 

DROP TABLE enterprise;
ALTER TABLE tmp RENAME TO enterprise;



-- 3.1.4  Remove duplicates ---------------------------------------------------
-- Entiteiten kunnen meermaals voorkomen: met een vorige rechtsvorm (oude rechtsvorm werd niet gescharpt) en bij discontinuïteit
-- vb. normale toestand, daarna gerechtelijke reorganisatie en daarna weer normaal


DROP TABLE IF EXISTS tmp; 
CREATE TABLE tmp AS
SELECT * FROM enterprise
QUALIFY ROW_NUMBER() OVER (PARTITION by EnterpriseNumber ORDER BY JuridicalForm DESC,
																  JuridicalSituation DESC) = 1;
DROP TABLE enterprise;
ALTER TABLE tmp RENAME TO enterprise;

-- SELECT COUNT(*) FROM enterprise; -- 1.820.068  //  2026-01-18  20:38
-- INSERT INTO counter SELECT *, 'Na verwijderen duplicates in enterprise' FROM vStatistics;

DROP TABLE IF EXISTS tmp;
CREATE TABLE tmp AS
SELECT  l.Enter, l.Link,  e.*
FROM enterprise e
JOIN linker l ON e.EnterpriseNumber = l.Enter;

DROP TABLE IF EXISTS enterprise;
ALTER TABLE tmp RENAME TO enterprise;

-- SELECT COUNT(*) FROM enterprise; -- 1.820.068  //  2026-02-16  12:18
-- INSERT INTO counter SELECT *, 'Merge Enterprise & Linker' FROM vStatistics;



-- 3.2    ACTIVITY ----------------------------------------------------------
-- 3.2.1  master :  merge linker & activity ---------------------------------																  

-- SELECT COUNT(*) FROM activity;  -- 22.171.322  2026-02-15 22:22
-- INSERT INTO counter SELECT *, 'Join linker en activity op link & enter met Union All' FROM vStatistics;

-- 3.2.2  tabel met het aantal Nacecode per onderneming  ----------------------
-- 
DROP TABLE IF EXISTS count_nacecode;
CREATE OR REPLACE TABLE count_nacecodes AS
SELECT 
    EntityNumber,
    COUNT(DISTINCT CASE WHEN Classification = 'MAIN' THEN NaceCode END) AS Count_Main,
    COUNT(DISTINCT CASE WHEN Classification = 'SECO' THEN NaceCode END) AS Count_Seco,
    COUNT(DISTINCT NaceCode) AS Total_NC
FROM activity
GROUP BY EntityNumber;

-- 3.2.3  create ranking columns for ActivityGroup ----------------------------
ALTER TABLE activity ADD COLUMN act_rank INT;

DROP TABLE IF EXISTS tmp;
CREATE OR REPLACE TABLE tmp AS
SELECT 
	*,
    CASE 
        WHEN ActivityGroup IN ('RSZ001', '6', '006') THEN 3
        WHEN ActivityGroup IN ('BTW001', '1', '001') THEN 2
        WHEN ActivityGroup IN ('OLK001', '3', '003') THEN 1
        WHEN ActivityGroup IN ('FOA001', '4', '004') THEN 4
        WHEN ActivityGroup IN ('AGO001', '7', '007') THEN 5
        WHEN ActivityGroup IN ('PPO001', '5', '005') THEN 6
        WHEN ActivityGroup IN ('EDR001', '2', '002') THEN 7
        ELSE 99 
    END AS act_rank
FROM activity;

DROP TABLE activity;
ALTER TABLE tmp RENAME TO activity;



-- 3.2.4  retain latest NACEVERSION & lowest rank from ACTIVITYGROUP
-- reset resources
SET preserve_insertion_order = FALSE;

DROP TABLE IF EXISTS tmp;
CREATE TABLE tmp AS
SELECT * FROM activity
QUALIFY RANK() OVER (PARTITION BY EntityNumber
    				 ORDER BY NaceVersion DESC, act_rank ASC) = 1;

DROP TABLE activity;
ALTER TABLE tmp RENAME TO activity;

-- SELECT COUNT(*) FROM activity;  -- 15.061.245 // 2026-02-23  19:47
-- INSERT INTO counter SELECT *, 'Enkel nieuwste activiteiten (volgens naceversion) behouden' FROM vStatistics;

-- 3.2.5 clean-up activity ----------------------------------------------------

-- Verwijder activity 'SECO'
DROP TABLE IF EXISTS tmp;
CREATE TABLE tmp AS
SELECT * FROM activity
QUALIFY ROW_NUMBER() OVER (PARTITION BY EntityNumber
						 ORDER BY Classification ASC) = 1;

DROP TABLE activity;
ALTER TABLE tmp RENAME TO activity;

-- SELECT COUNT(*) FROM activity;  -- 2.671.762 // 2026-02-16  14:053
-- INSERT INTO counter SELECT *, 'Activity - enkel MAIN weerhouden. SECO verwijderen' FROM vStatistics;

-- Standaardiseer Nacecode format
DROP TABLE IF EXISTS tmp;
CREATE  TABLE tmp AS 
SELECT 
    * EXCLUDE (Classification, act_rank, NaceCode),                 -- 1. Neem alle kolommen behalve de 'oude' NaceCode
    RPAD(substr(Nacecode, 1, 5), 5, '0')  -- 2. Bereken de 'nieuwe' NaceCode
    AS NaceCode                           -- 3. Geef deze nieuwe kolom weer de oorspronkelijke naam
FROM activity;

DROP TABLE activity;
ALTER TABLE tmp RENAME TO activity;


-- Verwijder duplicaten op ActivityGroup & NaceCode
DROP TABLE IF EXISTS tmp;
CREATE TABLE tmp AS
SELECT * FROM activity
QUALIFY ROW_NUMBER() OVER (PARTITION BY EntityNumber
						   ORDER BY ActivityGroup ASC, NaceCode ASC) = 1;

DROP TABLE activity;
ALTER TABLE tmp RENAME TO activity;
ALTER TABLE activity DROP ActivityGroup;

-- SELECT COUNT(*) FROM activity;  -- 2.671.762 // 2026-02-16  14:06
-- INSERT INTO counter SELECT *, 'Duplicaten op ActivityGroup & NaceCode verwijderd' FROM vStatistics;


-- 3.3    MODIFY DENOMINATION -------------------------------------------------
-- 3.3.1  clean-up denomination -----------------------------------------------																  
--

-- SELECT COUNT(*) FROM denomination;  -- 3.016.123 // 2026-02-16  14:24
-- INSERT INTO counter SELECT *, 'Denomination met alle taalcodes' FROM vStatistics;

-- Slechts 1 taal overhouden. Indien meerdere talen dan Nederlands als prioriteir
-- my_lang toeveoegen voor ranking
CREATE OR REPLACE TABLE denomination AS 
SELECT 
    *, 
    CASE language
        WHEN 2 THEN 1  -- Nederlands
        WHEN 1 THEN 2  -- Frans
        WHEN 3 THEN 3
        WHEN 4 THEN 4
        WHEN 0 THEN 5
        ELSE 99 
    END AS my_lang
FROM denomination
QUALIFY ROW_NUMBER() OVER (PARTITION BY EntityNumber
						   ORDER BY my_lang ASC,
									TypeOfDenomination ASC) = 1;

-- Verwijder overbodige kolommen
CREATE OR REPLACE TABLE denomination AS 
SELECT * EXCLUDE (Language, TypeOfDenomination, my_lang)
FROM denomination;


-- SELECT COUNT(*) FROM denomination;  -- 2.886.727 // 2026-02-16  14:36
-- INSERT INTO counter SELECT *, 'Denomination met hoofdtaal en maatsch. benaming' FROM vStatistics;


-- Verwijder hoofdletters uit naam
DROP TABLE IF EXISTS tmp;
CREATE TABLE tmp AS 
SELECT 
    * EXCLUDE (Denomination),
    -- We maken alles klein, splitsen op spaties, maken de 1e letter groot en plakken alles weer vast
    list_aggregate(
        list_transform(
            string_split(lower(Denomination), ' '), 
            x -> upper(substring(x, 1, 1)) || substring(x, 2)
        ), 
        'string_agg', ' '
    ) AS Denomination
FROM denomination;

DROP TABLE denomination;
ALTER TABLE tmp RENAME TO denomination;



-- Verwijder " (double quotes) uit denomination
DROP TABLE IF EXISTS tmp;
CREATE TABLE tmp AS
SELECT  
    de.* EXCLUDE (Denomination),
    trim(regexp_replace(regexp_replace(Denomination, '[''"]', ''), '\\s+', ' ', 'g')) AS Denomination 
      -- Replace verwijdert dubbele aabhalingstekens aan begin en einde
      -- trim verwijdert spaties vooraan en achteraan
FROM denomination de
WHERE NOT regexp_matches(de.Denomination, '(?i)(ver.*eig|ass.*propr|vme|acp)');  -- Verwijder VME's

DROP TABLE denomination;
ALTER TABLE tmp RENAME TO denomination;


-- 3.4    MODIFY ADDRESS ------------------------------------------------------
-- 3.2.1  clean-up address ----------------------------------------------------																  

-- SELECT COUNT(EntityNumber) FROM address;  -- 2.642.227 // 2026-02-15  18:39
-- INSERT INTO counter SELECT *, 'Address raw data' FROM vStatistics;

-- clean-up address - en behoud 1 type van address (voorkeur maatsch. zetel)
CREATE OR REPLACE TABLE tmp AS
SELECT 
	EntityNumber,	
	TypeOfAddress,
	CountryNL as Country,
	CAST(Zipcode AS VARCHAR) AS Zipcode,
	MunicipalityNL as Municipality,
	StreetNL as Street,
	CAST(HouseNumber AS VARCHAR) AS HouseNumber,
	CASE TypeOfAddress
        WHEN 'REGO' THEN 1  -- Maatschappelijke zetel
        WHEN 'BAET' THEN 2  -- Vestigingseenheid
        WHEN 'ABBR' THEN 3  -- Bijhuis
        ELSE 4 
    END AS my_address	
FROM address 
QUALIFY ROW_NUMBER() OVER (PARTITION BY EntityNumber
						   ORDER BY TypeOfAddress ASC) = 1;

DROP TABLE Address;
ALTER TABLE tmp RENAME TO address;

-- SELECT COUNT(*) FROM address;  -- 2.611.651 // 2026-02-16  15:00
-- INSERT INTO counter SELECT *, 'Address met één TypeOfAddress' FROM vStatistics;

-- Verwijder overbodige kolommen
CREATE OR REPLACE TABLE address AS 
SELECT * EXCLUDE (TypeOfAddress, my_address)
FROM address;

-- Add Provincie as REGION
ALTER TABLE activity ADD COLUMN Region VARCHAR(4);
ALTER TABLE activity ADD COLUMN nZipcode INTEGER;

CREATE OR REPLACE TABLE address AS
SELECT *,
		CASE
    		WHEN Country IS NULL AND Zipcode ~ '^[0-9]+$' THEN CAST(Zipcode AS INTEGER)
    		ELSE NULL
		END as nZipcode
FROM address;
	        
CREATE OR REPLACE TABLE address AS
SELECT *,
		CASE
		    WHEN Country IS NULL THEN
		        CASE
		            WHEN CAST(nZipcode AS INTEGER) BETWEEN 1000 AND 1299 THEN 'Bxl'
		            WHEN CAST(nZipcode AS INTEGER) BETWEEN 1300 AND 1499 THEN 'Br_W'
		            WHEN CAST(nZipcode AS INTEGER) BETWEEN 1500 AND 1999 THEN 'Br_V'
		            WHEN CAST(nZipcode AS INTEGER) BETWEEN 2000 AND 2999 THEN 'Antw'
		            WHEN CAST(nZipcode AS INTEGER) BETWEEN 3000 AND 3499 THEN 'Br_V'
		            WHEN CAST(nZipcode AS INTEGER) BETWEEN 3500 AND 3999 THEN 'Limb'
		            WHEN CAST(nZipcode AS INTEGER) BETWEEN 4000 AND 4999 THEN 'Luik'
		            WHEN CAST(nZipcode AS INTEGER) BETWEEN 5000 AND 5999 THEN 'Nam'
		            WHEN CAST(nZipcode AS INTEGER) BETWEEN 6000 AND 6599 THEN 'Hene'
		            WHEN CAST(nZipcode AS INTEGER) BETWEEN 7000 AND 7999 THEN 'Hene'
		            WHEN CAST(nZipcode AS INTEGER) BETWEEN 8000 AND 8999 THEN 'Vl_W'
		            WHEN CAST(nZipcode AS INTEGER) BETWEEN 9000 AND 9999 THEN 'Vl_O'
		            ELSE NULL
		        END
		    ELSE NULL
		END  AS Region
FROM address;


-- 3.3    MERGING -------------------------------------------------------------
-- 3.3.1  Enterprise_Denomination ---------------------------------------------																  

-- SELECT COUNT(*) FROM enterprise;  -- 1.820.068  2026-02-16 18:30
-- SELECT COUNT(*) FROM linker;  -- 1.820.068  2026-02-16 18:30

-- Merge enterprise (1.820.068) met denomination (1.820.068)
-- Sluit uit: alle VME's (vereniging medeeigenaars)
-- Maak nieuw veld met opgekuiste naam



DROP TABLE IF EXISTS enter_denom;
CREATE TABLE enter_denom AS
SELECT  
    en.* EXCLUDE (EnterpriseNumber, Status, Estab_count),
    de.denomination,
FROM Enterprise en
LEFT JOIN denomination de ON en.Enter = de.EntityNumber;

-- SELECT COUNT(*) FROM enter_denom;  -- 1.734.093  2026-02-17 16:00


-- 3.3.2  Enterprise_Denomination_Activity AS kbo_full  -----------------------				
DROP TABLE IF EXISTS kbo_full;
CREATE TABLE kbo_full AS
SELECT  
        en.Enter as EntityNumber,
        en.Link,
        en.Denomination,
        en.* EXCLUDE (Enter, Link, Denomination),
		ac.NaceCode,
		ad.*
FROM enter_denom en
LEFT JOIN activity ac ON en.Link = ac.EntityNumber
LEFT JOIN address ad ON en.Link = ad.EntityNumber;


-- SELECT COUNT(*) FROM kbo_full; -- 1.820.068  2026-02-23  19:50
-- INSERT INTO counter SELECT *, 'Join enter_denom, activity and address' FROM vStatistics;

-- 3.3.3 Update NaceCode with mapping tables ----------------------------------
-- Dit kan nu pas omdat denomination gekoppeld moet zijn

-- LOAD TABLE 1  --------------------------------------------------------------

DROP TABLE IF EXISTS my_map_1;
CREATE TABLE my_map_1 AS
SELECT *
FROM read_csv('D:/Documents/03__Coronasubsidies/10__Data Files/10.03  Excel Files/Update Nacecodes_Part1.csv',
    columns = {
        'EntityNumber': 'VARCHAR',
        'my_NCC': 'CHAR(5)'
    }
);

-- SELECT COUNT(*) FROM my_map_1; -- 253  2026-02-17  22:08

-- Toevoegen voorloop-nul aan EntityNumber (geen voorloop nul door door conversie van .csv)
CREATE OR REPLACE TABLE my_map_1 AS
SELECT  concat('0',EntityNumber) AS EntityNumber,
		my_NCC
FROM my_map_1;  

UPDATE kbo_full AS kb
SET NaceCode = m1.my_NCC
FROM my_map_1 AS m1
WHERE kb.EntityNumber = m1.EntityNumber;


-- LOAD TABLE 2 ---------------------------------------------------------------

DROP TABLE IF EXISTS my_map_2;
CREATE TABLE my_map_2 AS
SELECT *
FROM read_csv('D:\Documents\03__Coronasubsidies\10__Data Files\10.03  Excel Files\Update Nacecodes_Part2.csv',
    columns = {
        'Denomination': 'VARCHAR',
        'my_NCC': 'CHAR(5)'
    }
);

UPDATE kbo_full AS kb
SET NaceCode = m2.my_NCC
FROM my_map_2 AS m2
WHERE kb.Denomination ILIKE m2.Denomination || '%';


-- LOAD TABLE 3 ---------------------------------------------------------------

DROP TABLE IF EXISTS my_map_3;
CREATE TABLE my_map_3 AS
SELECT *
FROM read_csv('D:\Documents\03__Coronasubsidies\10__Data Files\10.03  Excel Files\Update Nacecodes_Part3.csv',
    columns = {
        'old_nc' : 'VARCHAR(5)',
    	'Denomination': 'VARCHAR',
        'my_NCC': 'CHAR(5)'
    }
);

UPDATE kbo_full kb
SET NaceCode = m3.my_NCC
FROM my_map_3 m3
WHERE kb.Denomination ILIKE m3.Denomination 
AND kb.NaceCode = m3.old_nc;

 
-- LOAD TABLE 4 ---------------------------------------------------------------

DROP TABLE IF EXISTS my_map_4;
CREATE TABLE my_map_4 AS
SELECT *
FROM read_csv('D:\Documents\03__Coronasubsidies\10__Data Files\10.03  Excel Files\Update Nacecodes Add Level One.csv',
    columns = {
        'P1': 'VARCHAR(1)',
    	'P2': 'VARCHAR(2)'
    }
);

-- Kolommen P1 tot P4 toevoegen   

DROP TABLE IF EXISTS tmp;
CREATE TABLE tmp AS 
SELECT 
    kb.*,  
    CAST(NULL AS VARCHAR) AS P1, 
    substr(NaceCode, 1, 2) AS P2,
    substr(NaceCode, 1, 3) AS P3,
    substr(NaceCode, 1, 4) AS P4
FROM kbo_full AS kb;

DROP TABLE kbo_full;
ALTER TABLE tmp RENAME TO kbo_full;

UPDATE kbo_full kb
SET P1 = m4.P1
FROM my_map_4 AS m4
WHERE m4.P2 = substr(kb.NaceCode, 1, 2);


-- 3.3.4  Transform kbo_full ---------------------------------------------------
-- Transform kbo_full

CREATE OR REPLACE TABLE tmp AS 
SELECT EntityNumber,
	   Link,
	   Denomination,
	   CAST(NaceCode AS INTEGER) AS nNacecode,
	   CAST(JuridicalForm AS INTEGER) AS JuridicalForm,
	   CAST(JuridicalSituation AS INTEGER) AS JuridicalSituation,
	   * EXCLUDE(EntityNumber, Link, Denomination, JuridicalForm, EntityNumber_1, JuridicalSituation)
FROM kbo_full;

DROP TABLE kbo_full;
ALTER TABLE tmp RENAME TO kbo_full;


-- SELECT COUNT(*) FROM kbo_full -- 1.820.068  2026-02-23  19:52
-- INSERT INTO counter SELECT *, 'Na transformaties in kbo_full' FROM vStatistics;

-- 3.3.5  Verwijder niet-economische entiteiten  ------------------------------
CREATE TABLE tmp AS
SELECT * FROM cs.main.kbo_full 
WHERE NOT (
(JuridicalForm IN (18, 19, 29, 30, 70, 129, 160) OR JuridicalForm BETWEEN 300 AND 454)
	AND (nNacecode > 79999 or nNacecode IS NULL)
OR SUBSTR(EntityNumber,1,2) IN ('02', '03')
OR SUBSTR(EntityNumber,1,2) IN ('09') AND nNacecode IS NULL
);

DROP TABLE kbo_full;
ALTER TABLE tmp RENAME TO kbo_full;

-- SELECT COUNT(*) FROM kbo_full
-- INSERT INTO counter SELECT *, 'Verwijder niet-economische entiteiten uit kbo_full' FROM vStatistics;


-- 4.0   READ-MERGE Corona Subsidies
DROP TABLE IF EXISTS cs;
CREATE TABLE cs AS
SELECT * FROM
read_csv('D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.01__Raw Data\S2023 Flatfile.csv');

-- SELECT COUNT(*) FROM cs; -- 106.266  2026-02-17  21:50

DROP TABLE IF EXISTS cs_full;
CREATE TABLE cs_full AS 
SELECT cs.*,
	   kb.* EXCLUDE EntityNumber		
FROM cs
LEFT JOIN kbo_full kb ON  cs.EntityNumber = kb.EntityNumber;

-- SELECT COUNT(*) FROM cs_full; -- 106.266  2026-02-17  21:50


-- 5.0   WRITE FILES   ---------------------------------------------------------
COPY kbo_full TO 'D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.02__Processed Data\SubPro_03\2020-12\F-03-kbo_full_2020-12-31.parquet' (FORMAT PARQUET);
COPY cs_full  TO 'D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.02__Processed Data\SubPro_03\2020-12\F-03-cs_full_2020-12-31.parquet' (FORMAT PARQUET);



-- 6.0   KBO summaries --------------------------------------------------------

COPY (
SELECT P1, COUNT(EntityNumber) AS "Aantal"
FROM kbo_full
GROUP BY P1
ORDER BY P1
) TO 'D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.02__Processed Data\SubPro_03\2020-12\F-03-kbo_Aantal_P1_2020-12-31.csv' (FORMAT csv);


COPY (
SELECT P2, COUNT(EntityNumber) AS "Aantal"
FROM kbo_full
GROUP BY P2
ORDER BY P2
) TO 'D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.02__Processed Data\SubPro_03\2020-12\F-03-kbo_Aantal_P2_2020-12-31.csv' (FORMAT csv);


COPY (
SELECT P3, COUNT(EntityNumber) AS "Aantal"
FROM kbo_full
GROUP BY P3
ORDER BY P3
) TO 'D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.02__Processed Data\SubPro_03\2020-12\F-03-kbo_Aantal_P3_2020-12-31.csv' (FORMAT csv);


COPY (
SELECT TypeOfEnterprise, COUNT(TypeOfEnterprise)
FROM kbo_full
GROUP BY TypeOfEnterprise
ORDER BY TypeOfEnterprise
) TO 'D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.02__Processed Data\SubPro_03\2020-12\F-03-kbo_type_of_enterprise_2020-12-31.csv' (FORMAT csv);


COPY (
SELECT Leeftijdscat, COUNT(Leeftijdscat)
FROM kbo_full
GROUP BY Leeftijdscat
ORDER BY Leeftijdscat
) TO 'D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.02__Processed Data\SubPro_03\2020-12\F-03-kbo_leeftijdscat_2020-12-31.csv' (FORMAT csv);


COPY (
SELECT Rechtsvorm, COUNT(Rechtsvorm)
FROM kbo_full
GROUP BY Rechtsvorm
ORDER BY Rechtsvorm
) TO 'D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.02__Processed Data\SubPro_03\2020-12\F-03-kbo_rechtsvorm_2020-12-31.csv' (FORMAT csv);


COPY (
SELECT JurSitCode, COUNT(JurSitCode)
FROM kbo_full
GROUP BY JurSitCode
ORDER BY JurSitCode
) TO 'D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.02__Processed Data\SubPro_03\2020-12\F-03-kbo_JurSitCode_2020-12-31.csv' (FORMAT csv);


COPY (
SELECT Region, COUNT(Region)
FROM kbo_full
GROUP BY Region
ORDER BY Region
) TO 'D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.02__Processed Data\SubPro_03\2020-12\F-03-kbo_region_2020-12-31.csv' (FORMAT csv);



-- 7.0   CS summaries --------------------------------------------------------

COPY (
SELECT P1, COUNT(EntityNumber) AS "Aantal"
FROM cs_full
GROUP BY P1
ORDER BY P1
) TO 'D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.02__Processed Data\SubPro_03\2020-12\F-03-cs_Aantal_P1_2020-12-31.csv' (FORMAT csv);


COPY (
SELECT P2, COUNT(EntityNumber) AS "Aantal"
FROM cs_full
GROUP BY P2
ORDER BY P2
) TO 'D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.02__Processed Data\SubPro_03\2020-12\F-03-cs_Aantal_P2_2020-12-31.csv' (FORMAT csv);


COPY (
SELECT P3, COUNT(EntityNumber) AS "Aantal"
FROM cs_full
GROUP BY P3
ORDER BY P3
) TO 'D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.02__Processed Data\SubPro_03\2020-12\F-03-cs_Aantal_P3_2020-12-31.csv' (FORMAT csv);


COPY (
SELECT TypeOfEnterprise, COUNT(TypeOfEnterprise)
FROM cs_full
GROUP BY TypeOfEnterprise
ORDER BY TypeOfEnterprise
) TO 'D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.02__Processed Data\SubPro_03\2020-12\F-03-cs_type_of_enterprise_2020-12-31.csv' (FORMAT csv);


COPY (
SELECT Leeftijdscat, COUNT(Leeftijdscat)
FROM cs_full
GROUP BY Leeftijdscat
ORDER BY Leeftijdscat
) TO 'D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.02__Processed Data\SubPro_03\2020-12\F-03-cs_leeftijdscat_2020-12-31.csv' (FORMAT csv);


COPY (
SELECT Rechtsvorm, COUNT(Rechtsvorm)
FROM cs_full
GROUP BY Rechtsvorm
ORDER BY Rechtsvorm
) TO 'D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.02__Processed Data\SubPro_03\2020-12\F-03-cs_rechtsvorm_2020-12-31.csv' (FORMAT csv);


COPY (
SELECT JuridicalSituation, COUNT(JuridicalSituation)
FROM cs_full
GROUP BY JuridicalSituation
ORDER BY JuridicalSituation
) TO 'D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.02__Processed Data\SubPro_03\2020-12\F-03-cs_juridicalSituation_2020-12-31.csv' (FORMAT csv);


COPY (
SELECT JurSitCode, COUNT(JurSitCode)
FROM cs_full
GROUP BY JurSitCode
ORDER BY JurSitCode
) TO 'D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.02__Processed Data\SubPro_03\2020-12\F-03-cs_JurSitCode_2020-12-31.csv' (FORMAT csv);


COPY (
SELECT Region, COUNT(Region)
FROM cs_full
GROUP BY Region
ORDER BY Region
) TO 'D:\Documents\12__Projects\01__Project-CS\01.01__Data\01.01.02__Processed Data\SubPro_03\2020-12\F-03-cs_region_2020-12-31.csv' (FORMAT csv);




-- ///////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////


