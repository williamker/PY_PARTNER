WITH cte_contracts AS (
    SELECT DISTINCT
        ctr.CONTRACT_ID
    FROM (
        SELECT
            CONTRACT_ID,
            TERMINATION_CODE,
            ROW_NUMBER() OVER (PARTITION BY CONTRACT_ID
                ORDER BY CONTRACT_EFFECT_DATE DESC, OPER_LVL1 DESC) AS ROW_NUM
        FROM dbo.INDIVIDUAL_CONTRACT
        WHERE MANAGEMENT_CENTER = 'CG_CLIENT'
          AND INVALID_FLAG = 'N'
    ) ctr
    WHERE ctr.ROW_NUM = 1
),

cte_active_coverages AS (
    SELECT
        cte_contracts.CONTRACT_ID,
        COVERAGE_CODE
    FROM cte_contracts
    JOIN [Ref].[SUBSCRIBED_PRODUCT]
        ON cte_contracts.CONTRACT_ID = [Ref].[SUBSCRIBED_PRODUCT].CONTRACT_ID
    WHERE
        PRODUCT_CODE NOT IN ('PROD_A', 'PROD_B', 'PROD_C', 'PROD_D', 'PROD_E', 'PROD_EXCL')
        AND RANK_NUM = 1
),

-- Members with an excluded product contract
cte_excluded_members AS (
    SELECT DISTINCT
        MBR.PERSON_ID
    FROM dbo.INSURED_MEMBER MBR
    JOIN [Ref].[SUBSCRIBED_PRODUCT] CTR
        ON MBR.CONTRACT_ID = CTR.CONTRACT_ID
    WHERE CTR.PRODUCT_CODE = 'PROD_EXCL'
),

cte_active_members AS (
    SELECT DISTINCT
        MBR.CONTRACT_ID,
        MBR.PERSON_ID,
        MBR.MEMBER_TYPE
    FROM (
        SELECT
            CONTRACT_ID,
            PERSON_ID,
            MEMBER_TYPE,
            RANK_NUM,
            FORMAT(ENROLLMENT_DATE, 'yyyyMMdd') AS CONTRACT_START,
            FORMAT(TERMINATION_DATE, 'yyyyMMdd') AS CONTRACT_END,
            ROW_NUMBER() OVER (
                PARTITION BY CONTRACT_ID, PERSON_ID, RANK_NUM
                ORDER BY
                    CONCAT(
                        FORMAT(ENROLLMENT_DATE, 'yyyyMMdd'),
                        RIGHT('0000' + CAST(OPER_LVL2 AS VARCHAR), 5),
                        RIGHT('0000' + CAST(OPER_LVL1 AS VARCHAR), 5)
                    ) DESC
            ) AS ROW_NUM
        FROM dbo.INSURED_MEMBER
        WHERE INVALID_FLAG = 'N'
    ) MBR
    WHERE MBR.ROW_NUM = 1
      AND ISNULL(CONTRACT_END, '99991231') >= GETDATE()
      AND MBR.PERSON_ID NOT IN (SELECT PERSON_ID FROM cte_excluded_members)
),

cte_persons AS (
    SELECT DISTINCT
        PERSON_ID,
        LAST_NAME,
        FIRST_NAME,
        TITLE_CODE,
        BIRTH_DATE,
        BIRTH_MONTH,
        BIRTH_YEAR
    FROM (
        SELECT
            PERSON_ID,
            TRIM(LAST_NAME) AS LAST_NAME,
            TRIM(FIRST_NAME) AS FIRST_NAME,
            STATUS_CODE,
            TITLE_CODE,
            FORMAT(EFFECT_START_DATE, 'yyyyMMdd') AS EFFECT_START_DATE,
            FORMAT(EFFECT_END_DATE, 'yyyyMMdd') AS EFFECT_END_DATE,
            FORMAT(BIRTH_DATE, 'dd/MM/yyyy') AS BIRTH_DATE,
            UPPER(FORMAT(BIRTH_DATE, 'MMMM', 'fr-FR')) AS BIRTH_MONTH,
            FORMAT(BIRTH_DATE, 'yyyy') AS BIRTH_YEAR,
            ROW_NUMBER() OVER (PARTITION BY PERSON_ID
                ORDER BY EFFECT_START_DATE DESC, EVENT_ID DESC) AS ROW_NUM
        FROM dbo.PHYSICAL_PERSON
        WHERE STATUS_CODE = 'VA'
    ) PER
    WHERE PER.ROW_NUM = 1
),

cte_addresses AS (
    SELECT DISTINCT
        X.PERSON_ID,
        REPLACE(TRIM(X.POSTAL_CODE), '@', '') AS POSTAL_CODE,
        X.CITY_NAME,
        X.COUNTRY_CODE,
        X.EVENT_ID,
        X.EFFECT_START_DATE,
        X.EFFECT_END_DATE,
        X.ROW_NUM
    FROM (
        SELECT PERSON_ID, POSTAL_CODE, CITY_NAME, COUNTRY_CODE, EVENT_ID,
            FORMAT(EFFECT_START_DATE, 'yyyyMMdd') AS EFFECT_START_DATE,
            FORMAT(EFFECT_END_DATE, 'yyyyMMdd') AS EFFECT_END_DATE,
            ROW_NUMBER() OVER (PARTITION BY PERSON_ID ORDER BY EFFECT_START_DATE DESC, EVENT_ID DESC) AS ROW_NUM
        FROM [dbo].[ADDRESS]
        WHERE ADDRESS.STATUS_CODE = 'VA'
    ) AS X
    WHERE X.ROW_NUM = 1
),

cte_member_address AS (
    SELECT DISTINCT
        MBR.CONTRACT_ID,
        MBR.PERSON_ID,
        MBR.MEMBER_TYPE,
        ADR.POSTAL_CODE,
        ADR.CITY_NAME,
        ADR.COUNTRY_CODE
    FROM cte_active_members MBR
    LEFT JOIN cte_addresses ADR ON MBR.PERSON_ID = ADR.PERSON_ID
    WHERE NOT EXISTS (
        SELECT 1
        FROM cte_active_coverages cov
        WHERE cov.CONTRACT_ID = MBR.CONTRACT_ID
    )
),

cte_primary_member_address AS (
    SELECT DISTINCT
        MBR.CONTRACT_ID,
        MBR.PERSON_ID,
        MBR.MEMBER_TYPE,
        ADR.POSTAL_CODE,
        ADR.CITY_NAME,
        ADR.COUNTRY_CODE
    FROM cte_active_members MBR
    INNER JOIN cte_addresses ADR ON MBR.PERSON_ID = ADR.PERSON_ID
    WHERE MBR.MEMBER_TYPE = 'PRIMARY'
),

cte_stock AS (
    SELECT DISTINCT
        ADH.CONTRACT_ID,
        ADH.PERSON_ID,
        ADH.MEMBER_TYPE,
        CASE
            WHEN ADH.POSTAL_CODE IS NULL AND ADH.CITY_NAME IS NULL AND ADH.COUNTRY_CODE IS NULL
            THEN PRI.POSTAL_CODE
            ELSE ADH.POSTAL_CODE
        END AS POSTAL_CODE,
        CASE
            WHEN ADH.POSTAL_CODE IS NULL AND ADH.CITY_NAME IS NULL AND ADH.COUNTRY_CODE IS NULL
            THEN PRI.CITY_NAME
            ELSE ADH.CITY_NAME
        END AS CITY_NAME,
        CASE
            WHEN ADH.POSTAL_CODE IS NULL AND ADH.CITY_NAME IS NULL AND ADH.COUNTRY_CODE IS NULL
            THEN PRI.COUNTRY_CODE
            ELSE ADH.COUNTRY_CODE
        END AS COUNTRY_CODE
    FROM cte_member_address ADH
    LEFT JOIN cte_primary_member_address PRI ON ADH.CONTRACT_ID = PRI.CONTRACT_ID
    WHERE ADH.PERSON_ID NOT IN (SELECT PERSON_ID FROM cte_excluded_members)
),

cte_weekly_stock AS (
    SELECT DISTINCT
        TRIM(CAST(PER.PERSON_ID AS VARCHAR(20))) AS IDENTIFIER,
        TRIM(PER.TITLE_CODE)  AS TITLE,
        ''                    AS HONORIFIC,
        ''                    AS LAST_NAME,
        ''                    AS FIRST_NAME,
        ''                    AS MAIDEN_NAME,
        ''                    AS NATIONALITY,
        ''                    AS BIRTH_DATE,
        ''                    AS BIRTH_COUNTRY,
        ''                    AS ADDRESS,
        ''                    AS POSTAL_CODE,
        ''                    AS CITY,
        ''                    AS COUNTRY,
        ''                    AS ID_NUMBER,
        ''                    AS ID_ISSUE_DATE,
        ''                    AS ID_TYPE,
        ''                    AS ISSUING_AUTHORITY,
        'CLIENT'              AS PERSON_TYPE,
        ''                    AS LEGAL_FORM,
        CASE
            WHEN PER.TITLE_CODE = 'M'   THEN 'M'
            WHEN PER.TITLE_CODE = 'MME' THEN 'F'
        END                   AS GENDER,
        ''                    AS BIRTH_MONTH,
        ''                    AS BIRTH_YEAR,
        ''                    AS BIRTH_CITY,
        TRIM(STK.CONTRACT_ID) AS CONTRACT_NUM,
        'INSURER_INDIV'       AS INSURER,
        ''                    AS CONTRACT_TYPE,
        ''                    AS CLAIM_REF,
        ''                    AS OCCUPATION,
        ''                    AS SKIP_GDA,
        ''                    AS SKIP_PPE
    FROM cte_stock STK
    INNER JOIN cte_persons PER ON PER.PERSON_ID = STK.PERSON_ID
)
SELECT *
FROM cte_weekly_stock
ORDER BY 1
