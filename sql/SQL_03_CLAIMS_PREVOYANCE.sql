WITH cte_claim_beneficiaries AS (
    SELECT DISTINCT
        CLG.CONTRACT_ID,
        CLB.GUARANTEE_ID,
        CLB.BENEF_LAST_NAME,
        CLB.BENEF_FIRST_NAME,
        CLB.BENEFICIARY_ID,
        CLB.BENEF_GENDER,
        CLB.BENEF_TITLE,
        FORMAT(CLB.BENEF_BIRTH_DATE, 'dd/MM/yyyy')             AS BENEF_BIRTH_DATE,
        UPPER(FORMAT(CLB.BENEF_BIRTH_DATE, 'MMMM', 'fr-FR'))   AS BENEF_BIRTH_MONTH,
        FORMAT(CLB.BENEF_BIRTH_DATE, 'yyyy')                    AS BENEF_BIRTH_YEAR,
        CLB.BENEF_POSTAL_CODE                                   AS POSTAL_CODE,
        CLB.BENEF_COUNTRY                                       AS COUNTRY_CODE,
        FORMAT(CLB.LAST_UPDATE, 'dd/mm/yyyy')                   AS LAST_UPDATE,
        CLR.VINTAGE_YEAR,
        CLR.SEQUENCE_ID
    FROM dbo.CLAIM_RECORD CLR
    INNER JOIN dbo.CLAIM_GUARANTEE    CLG ON CLR.CLAIM_SYS_ID = CLG.CLAIM_SYS_ID
    INNER JOIN dbo.CLAIM_BENEFICIARY  CLB ON CLB.CLAIM_SYS_ID = CLG.CLAIM_SYS_ID
                                         AND CLB.GUARANTEE_ID  = CLG.GUARANTEE_ID
    WHERE
        CLR.CLAIM_TYPE IN ('DECES', 'CHOM', 'DEP', 'RACHA', 'FRIDM', 'INCAP', 'INVAL', 'INAPR')
        AND FORMAT(CLB.LAST_UPDATE, 'yyyyMMdd') BETWEEN FORMAT(GETDATE()-1, 'yyyyMMdd') AND FORMAT(GETDATE(), 'yyyyMMdd')
),

cte_prevoyance_claims AS (
    SELECT DISTINCT
        CLG.CONTRACT_ID,
        CLB.GUARANTEE_ID,
        CLB.BENEF_LAST_NAME,
        CLB.BENEF_FIRST_NAME,
        CLB.BENEFICIARY_ID,
        CLB.BENEF_GENDER,
        CLB.BENEF_TITLE,
        FORMAT(CLB.BENEF_BIRTH_DATE, 'dd/MM/yyyy')             AS BENEF_BIRTH_DATE,
        UPPER(FORMAT(CLB.BENEF_BIRTH_DATE, 'MMMM', 'fr-FR'))   AS BENEF_BIRTH_MONTH,
        FORMAT(CLB.BENEF_BIRTH_DATE, 'yyyy')                    AS BENEF_BIRTH_YEAR,
        CLB.BENEF_POSTAL_CODE                                   AS POSTAL_CODE,
        CLB.BENEF_COUNTRY                                       AS COUNTRY_CODE,
        FORMAT(CLB.LAST_UPDATE, 'dd/mm/yyyy')                   AS LAST_UPDATE,
        CLRD.VINTAGE_YEAR,
        CLRD.SEQUENCE_ID
    FROM dbo.CLAIM_EVENT EVT
    INNER JOIN dbo.PREVOYANCE_ACCOUNT PVA
        ON  EVT.CLAIM_SYS_ID          = PVA.CLAIM_SYS_ID
        AND EVT.CLAIM_ID               = PVA.CLAIM_ID
        AND PVA.FLOW_TYPE              = 'A'
        AND PVA.CURRENT_FLAG           = 'Y'
        AND PVA.MOVEMENT_TYPE          = 'C'
        AND PVA.ACCOUNT_STATUS         = 'ADC'
        AND PVA.SUBSCRIBED_COVERAGE    = 'GAR_EDUC'
    INNER JOIN dbo.CLAIM_RECORD CLRD
        ON  EVT.CLAIM_SYS_ID = CLRD.CLAIM_SYS_ID
        AND EVT.CLAIM_ID     = CLRD.CLAIM_ID
    INNER JOIN dbo.CLAIM_GUARANTEE CLG
        ON  EVT.CLAIM_SYS_ID = CLG.CLAIM_SYS_ID
    INNER JOIN dbo.CLAIM_BENEFICIARY CLB
        ON  CLB.CLAIM_SYS_ID = CLG.CLAIM_SYS_ID
        AND CLB.GUARANTEE_ID  = CLG.GUARANTEE_ID
    WHERE EVT.EVENT_TYPE   = 'DRTED'
      AND EVT.EVENT_STATUS  = 'VAL'
      AND EVT.CLAIM_STATUS  = 'OUV'
),

cte_all_claims AS (
    SELECT
        CONTRACT_ID,
        GUARANTEE_ID,
        BENEF_LAST_NAME,
        BENEF_FIRST_NAME,
        BENEFICIARY_ID,
        BENEF_GENDER,
        BENEF_TITLE,
        BENEF_BIRTH_DATE,
        BENEF_BIRTH_MONTH,
        BENEF_BIRTH_YEAR,
        POSTAL_CODE,
        COUNTRY_CODE,
        LAST_UPDATE,
        VINTAGE_YEAR,
        SEQUENCE_ID
    FROM (
        SELECT * FROM cte_claim_beneficiaries
        UNION
        SELECT * FROM cte_prevoyance_claims
    ) l_union
),

cte_addresses AS (
    SELECT DISTINCT
        X.PERSON_ID,
        REPLACE(TRIM(X.POSTAL_CODE), '"', '') AS POSTAL_CODE,
        X.CITY_NAME,
        X.COUNTRY_CODE
    FROM (
        SELECT PERSON_ID, POSTAL_CODE, CITY_NAME, COUNTRY_CODE,
            FORMAT(EFFECT_START_DATE, 'yyyyMMdd') AS EFFECT_START_DATE,
            FORMAT(EFFECT_END_DATE,   'yyyyMMdd') AS EFFECT_END_DATE,
            ROW_NUMBER() OVER (PARTITION BY PERSON_ID ORDER BY EFFECT_START_DATE DESC, EVENT_ID DESC) AS ROW_NUM
        FROM [dbo].[ADDRESS]
        WHERE ADDRESS.STATUS_CODE = 'VA'
    ) AS X
    WHERE X.ROW_NUM = 1
),

cte_beneficiaries AS (
    SELECT DISTINCT
        CLM.BENEFICIARY_ID,
        CLM.BENEF_TITLE,
        CLM.BENEF_LAST_NAME,
        CLM.BENEF_FIRST_NAME,
        ISNULL(CLM.BENEF_BIRTH_DATE,  '') AS BENEF_BIRTH_DATE,
        ISNULL(CLM.BENEF_BIRTH_MONTH, '') AS BENEF_BIRTH_MONTH,
        ISNULL(CLM.BENEF_BIRTH_YEAR,  '') AS BENEF_BIRTH_YEAR,
        CLM.CONTRACT_ID,
        REPLACE(TRIM(ADR.POSTAL_CODE), '"', '') AS POSTAL_CODE,
        ADR.CITY_NAME,
        ADR.COUNTRY_CODE
    FROM cte_all_claims CLM
    LEFT JOIN cte_addresses ADR ON ADR.PERSON_ID = CLM.BENEFICIARY_ID
),

cte_primary_member AS (
    SELECT
        MBR1.CONTRACT_ID,
        MBR1.PERSON_ID,
        MBR1.MEMBER_TYPE
    FROM dbo.INSURED_MEMBER MBR1
    WHERE
        (CONVERT(VARCHAR, MBR1.OPERATION_DATE, 112) +
         RIGHT('0000' + CAST(MBR1.OPER_LVL2 AS VARCHAR), 4) +
         RIGHT('0000' + CAST(MBR1.OPER_LVL1 AS VARCHAR), 4)) =
        (SELECT MAX(CONVERT(VARCHAR, MBR2.OPERATION_DATE, 112) +
                    RIGHT('0000' + CAST(MBR2.OPER_LVL2 AS VARCHAR), 4) +
                    RIGHT('0000' + CAST(MBR2.OPER_LVL1 AS VARCHAR), 4))
         FROM dbo.INSURED_MEMBER MBR2
         WHERE MBR2.CONTRACT_ID = MBR1.CONTRACT_ID
           AND MBR2.RANK_NUM    = MBR1.RANK_NUM
           AND MBR2.INVALID_FLAG = 'N'
           AND MBR2.STATUS_CODE  = 'VA')
    AND CONVERT(VARCHAR, MBR1.ENROLLMENT_DATE, 112) <= CONVERT(VARCHAR, GETDATE(), 112)
    AND ISNULL(MBR1.TERMINATION_DATE, '99991231') > CONVERT(VARCHAR, GETDATE(), 112)
    AND MBR1.MEMBER_TYPE = 'PRIMARY'
),

cte_member_address AS (
    SELECT
        MBR.CONTRACT_ID,
        MBR.PERSON_ID,
        MBR.MEMBER_TYPE,
        ADR.POSTAL_CODE,
        ADR.CITY_NAME,
        ADR.COUNTRY_CODE
    FROM cte_primary_member MBR
    INNER JOIN cte_addresses ADR ON MBR.PERSON_ID = ADR.PERSON_ID
)

SELECT DISTINCT
    TRIM(CAST(BENEF.BENEFICIARY_ID AS VARCHAR(20))) AS IDENTIFIER,
    BENEF.BENEF_TITLE           AS TITLE,
    ''                          AS HONORIFIC,
    ''                          AS LAST_NAME,
    ''                          AS FIRST_NAME,
    ''                          AS MAIDEN_NAME,
    ''                          AS NATIONALITY,
    ''                          AS BIRTH_DATE,
    ''                          AS BIRTH_COUNTRY,
    ''                          AS ADDRESS,
    ''                          AS POSTAL_CODE,
    ''                          AS CITY,
    ''                          AS COUNTRY,
    ''                          AS ID_NUMBER,
    ''                          AS ID_ISSUE_DATE,
    ''                          AS ID_TYPE,
    ''                          AS ISSUING_AUTHORITY,
    'BENEFICIARY'               AS PERSON_TYPE,
    ''                          AS LEGAL_FORM,
    CASE
        WHEN BENEF.BENEF_TITLE = 'M'   THEN 'M'
        WHEN BENEF.BENEF_TITLE = 'MME' THEN 'F'
    END                         AS GENDER,
    ''                          AS BIRTH_MONTH,
    BENEF.BENEF_BIRTH_YEAR      AS BIRTH_YEAR,
    ''                          AS BIRTH_CITY,
    TRIM(BENEF.CONTRACT_ID)     AS CONTRACT_NUM,
    'INSURER_INDIV'             AS INSURER,
    ''                          AS CONTRACT_TYPE,
    ''                          AS CLAIM_REF,
    ''                          AS OCCUPATION,
    ''                          AS SKIP_GDA,
    ''                          AS SKIP_PPE
FROM cte_beneficiaries BENEF
LEFT JOIN cte_member_address ADR ON ADR.CONTRACT_ID = BENEF.CONTRACT_ID
ORDER BY IDENTIFIER, BENEF_LAST_NAME, BENEF_FIRST_NAME
