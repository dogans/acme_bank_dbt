/*
  rpt_bddk_npl
  ════════════
  BDDK Monthly NPL Report — Takipteki Krediler Raporu.

  Required format per BDDK Sermaye Yeterliliği ve Raporlama Yönetmeliği.
  Breaks down NPL exposure by:
    - Loan type (Kredi Türü)
    - BDDK Group (3, 4, 5)
    - Customer type (Bireysel / Kurumsal / KOBİ)

  Grain: one row per (report_period, loan_type_category,
                       bddk_group, customer_type_category)
*/

with

npl_loans as (
    select * from {{ ref('fct_npl_classification') }}
),

-- Report period = first day of the current month
report_period as (
    select trunc(sysdate, 'MM') as report_period from dual
),

aggregated as (
    select
        rp.report_period,

        -- ── BDDK loan type mapping ────────────────────────
        -- BDDK groups loans as: Bireysel / Ticari / Diğer
        case n.loan_type
            when 'CONSUMER'          then 'BIREYSEL_KREDI'
            when 'MORTGAGE'          then 'KONUT_KREDISI'
            when 'AUTO'              then 'TASIT_KREDISI'
            when 'BUSINESS'          then 'ISLETME_KREDISI'
            when 'SPOT'              then 'TICARI_KREDI'
            when 'REVOLVING'         then 'TICARI_KREDI'
            when 'LETTER_OF_CREDIT'  then 'GAYRINAKDI_KREDI'
            when 'LETTER_OF_GUARANTEE' then 'GAYRINAKDI_KREDI'
            when 'EXPORT'            then 'IHRACAT_KREDISI'
            when 'AGRICULTURE'       then 'TARIM_KREDISI'
            else 'DIGER_KREDI'
        end                                         as loan_type_category,

        n.bddk_group,
        n.bddk_group_desc,

        -- ── Customer type category ───────────────────────
        case n.customer_type
            when 'RETAIL'    then 'BIREYSEL'
            when 'CORPORATE' then 'KURUMSAL'
            when 'SME'       then 'KOBI'
            when 'PRIVATE'   then 'BIREYSEL'
            else 'DIGER'
        end                                         as customer_type_category,

        -- ── NPL amounts ──────────────────────────────────
        count(*)                                    as loan_count,
        round(sum(n.outstanding_principal_try), 2)  as gross_npl_try,
        round(sum(n.provision_amount_try), 2)       as provision_try,
        round(sum(n.net_exposure_try), 2)           as net_npl_try,
        round(sum(nvl(n.collateral_value, 0)), 2)   as collateral_try,

        -- DPD breakdown within NPL
        count(case when n.days_past_due between 90 and 180  then 1 end)
                                                    as dpd_90_180_count,
        count(case when n.days_past_due between 181 and 360 then 1 end)
                                                    as dpd_181_360_count,
        count(case when n.days_past_due > 360               then 1 end)
                                                    as dpd_360_plus_count

    from npl_loans n
    cross join report_period rp
    group by
        rp.report_period,
        case n.loan_type
            when 'CONSUMER'          then 'BIREYSEL_KREDI'
            when 'MORTGAGE'          then 'KONUT_KREDISI'
            when 'AUTO'              then 'TASIT_KREDISI'
            when 'BUSINESS'          then 'ISLETME_KREDISI'
            when 'SPOT'              then 'TICARI_KREDI'
            when 'REVOLVING'         then 'TICARI_KREDI'
            when 'LETTER_OF_CREDIT'  then 'GAYRINAKDI_KREDI'
            when 'LETTER_OF_GUARANTEE' then 'GAYRINAKDI_KREDI'
            when 'EXPORT'            then 'IHRACAT_KREDISI'
            when 'AGRICULTURE'       then 'TARIM_KREDISI'
            else 'DIGER_KREDI'
        end,
        n.bddk_group,
        n.bddk_group_desc,
        case n.customer_type
            when 'RETAIL'    then 'BIREYSEL'
            when 'CORPORATE' then 'KURUMSAL'
            when 'SME'       then 'KOBI'
            when 'PRIVATE'   then 'BIREYSEL'
            else 'DIGER'
        end
)

select * from aggregated
order by
    report_period,
    loan_type_category,
    bddk_group,
    customer_type_category
