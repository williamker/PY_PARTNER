WITH cte_contracts AS (
    SELECT DISTINCT
        ctr.CONTRACT_ID,
        ctr.LAST_UPDATE AS CONTRACT_UPDATED
    FROM (
        SELECT
            CONTRACT_ID,
            TERMINATION_CODE,
            FORMAT(LAST_UPDATE, 'yyyyMMdd') AS LAST_UPDATE,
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
        MBR.MEMBER_TYPE,
        LAST_UPDATE AS MEMBER_UPDATED
    FROM (
        SELECT
            CONTRACT_ID,
            PERSON_ID,
            MEMBER_TYPE,
            RANK_NUM,
            FORMAT(ENROLLMENT_DATE, 'yyyyMMdd') AS CONTRACT_START,
            FORMAT(TERMINATION_DATE, 'yyyyMMdd') AS CONTRACT_END,
            TERMINATION_CODE,
            TERMINATION_DATE,
            FORMAT(LAST_UPDATE, 'yyyyMMdd') AS LAST_UPDATE,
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
        BIRTH_YEAR,
        LAST_UPDATE AS PERSON_UPDATED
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
            PROFESSION_CODE,
            FORMAT(LAST_UPDATE, 'yyyyMMdd') AS LAST_UPDATE,
            GENDER_CODE,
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
        X.POSTAL_CODE,
        X.CITY_NAME,
        X.COUNTRY_CODE,
        X.LAST_UPDATE AS ADDRESS_UPDATED
    FROM (
        SELECT PERSON_ID, POSTAL_CODE, CITY_NAME, COUNTRY_CODE, EVENT_ID,
            FORMAT(EFFECT_START_DATE, 'yyyyMMdd') AS EFFECT_START_DATE,
            FORMAT(EFFECT_END_DATE, 'yyyyMMdd') AS EFFECT_END_DATE,
            FORMAT(LAST_UPDATE, 'yyyyMMdd') AS LAST_UPDATE,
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

cte_delta AS (
    SELECT DISTINCT
        MBR.CONTRACT_ID,
        MBR.PERSON_ID,
        MBR.MEMBER_TYPE,
        ADR.POSTAL_CODE,
        ADR.CITY_NAME,
        ADR.COUNTRY_CODE,
        PER.LAST_NAME,
        PER.FIRST_NAME,
        PER.TITLE_CODE,
        PER.BIRTH_DATE,
        PER.BIRTH_MONTH,
        PER.BIRTH_YEAR,
        MBR.MEMBER_UPDATED,
        CTR.CONTRACT_UPDATED,
        ADR.ADDRESS_UPDATED,
        PER.PERSON_UPDATED
    FROM cte_active_members MBR
    INNER JOIN cte_contracts CTR ON MBR.CONTRACT_ID = CTR.CONTRACT_ID
    INNER JOIN cte_persons PER   ON MBR.PERSON_ID   = PER.PERSON_ID
    LEFT JOIN  cte_addresses ADR ON MBR.PERSON_ID   = ADR.PERSON_ID
    WHERE MEMBER_UPDATED   BETWEEN FORMAT(GETDATE()-1, 'yyyyMMdd') AND FORMAT(GETDATE(), 'yyyyMMdd')
       OR CONTRACT_UPDATED BETWEEN FORMAT(GETDATE()-1, 'yyyyMMdd') AND FORMAT(GETDATE(), 'yyyyMMdd')
       OR ADDRESS_UPDATED  BETWEEN FORMAT(GETDATE()-1, 'yyyyMMdd') AND FORMAT(GETDATE(), 'yyyyMMdd')
       OR PERSON_UPDATED   BETWEEN FORMAT(GETDATE()-1, 'yyyyMMdd') AND FORMAT(GETDATE(), 'yyyyMMdd')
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

cte_delta_with_address AS (
    SELECT DISTINCT
        DELTA.CONTRACT_ID,
        DELTA.PERSON_ID,
        DELTA.MEMBER_TYPE,
        CASE
            WHEN DELTA.POSTAL_CODE IS NULL AND DELTA.CITY_NAME IS NULL AND DELTA.COUNTRY_CODE IS NULL
            THEN PRI.POSTAL_CODE
            ELSE DELTA.POSTAL_CODE
        END AS POSTAL_CODE,
        CASE
            WHEN DELTA.POSTAL_CODE IS NULL AND DELTA.CITY_NAME IS NULL AND DELTA.COUNTRY_CODE IS NULL
            THEN PRI.CITY_NAME
            ELSE DELTA.CITY_NAME
        END AS CITY_NAME,
        CASE
            WHEN DELTA.POSTAL_CODE IS NULL AND DELTA.CITY_NAME IS NULL AND DELTA.COUNTRY_CODE IS NULL
            THEN PRI.COUNTRY_CODE
            ELSE DELTA.COUNTRY_CODE
        END AS COUNTRY_CODE,
        DELTA.LAST_NAME,
        DELTA.FIRST_NAME,
        DELTA.TITLE_CODE,
        ISNULL(DELTA.BIRTH_DATE,   '') AS BIRTH_DATE,
        ISNULL(DELTA.BIRTH_MONTH,  '') AS BIRTH_MONTH,
        ISNULL(DELTA.BIRTH_YEAR,   '') AS BIRTH_YEAR
    FROM cte_delta DELTA
    LEFT JOIN cte_primary_member_address PRI ON PRI.CONTRACT_ID = DELTA.CONTRACT_ID
)

SELECT DISTINCT
    TRIM(CAST(PERSON_ID AS VARCHAR(20))) AS IDENTIFIER,
    TRIM(TITLE_CODE)  AS TITLE,
    ''                AS HONORIFIC,
    ''                AS LAST_NAME,
    ''                AS FIRST_NAME,
    ''                AS MAIDEN_NAME,
    ''                AS NATIONALITY,
    ''                AS BIRTH_DATE,
    ''                AS BIRTH_COUNTRY,
    ''                AS ADDRESS,
    ''                AS POSTAL_CODE,
    ''                AS CITY,
    ''                AS COUNTRY,
    ''                AS ID_NUMBER,
    ''                AS ID_ISSUE_DATE,
    ''                AS ID_TYPE,
    ''                AS ISSUING_AUTHORITY,
    'CLIENT'          AS PERSON_TYPE,
    ''                AS LEGAL_FORM,
    CASE
        WHEN TITLE_CODE = 'M'   THEN 'M'
        WHEN TITLE_CODE = 'MME' THEN 'F'
    END               AS GENDER,
    ''                AS BIRTH_MONTH,
    ''                AS BIRTH_YEAR,
    ''                AS BIRTH_CITY,
    TRIM(CONTRACT_ID) AS CONTRACT_NUM,
    'INSURER_INDIV'   AS INSURER,
    ''                AS CONTRACT_TYPE,
    ''                AS CLAIM_REF,
    ''                AS OCCUPATION,
    ''                AS SKIP_GDA,
    ''                AS SKIP_PPE
FROM cte_delta_with_address
ORDER BY IDENTIFIER, LAST_NAME, FIRST_NAME
