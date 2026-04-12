/*
  fct_npl_classification
  ══════════════════════
  NPL (Takipteki Kredi) classification table.
  Shows all BDDK Group 3, 4, and 5 loans with provision amounts
  and net exposure after collateral.

  BDDK Classification (per BDDK Yönetmelik):
    Group 1 — Standard (Standart)
    Group 2 — Close Monitoring (Yakın İzleme)
    Group 3 — Substandard (Tahsil İmkanı Sınırlı)
    Group 4 — Doubtful (Tahsili Şüpheli)
    Group 5 — Loss (Zarar Niteliğindeki)

  Grain: one row per NPL loan
*/

with

loans as (
    select *
    from {{ ref('fct_loans') }}
    where bddk_group >= 3
),

risk_weights as (
    select risk_category, risk_weight_pct
    from {{ ref('risk_weights') }}
),

final as (
    select
        l.loan_id,
        l.customer_id,
        l.customer_name,
        l.customer_type,
        l.loan_type,
        l.currency,
        l.disbursement_date,
        l.maturity_date,
        l.last_payment_date,

        -- ── BDDK Classification ──────────────────────────
        l.bddk_group,
        l.bddk_group_desc,
        l.days_past_due,
        l.dpd_bucket,

        -- ── Exposure ─────────────────────────────────────
        l.outstanding_principal_try,
        l.collateral_value,
        l.ltv_ratio,

        -- Net exposure after collateral (floor at 0)
        greatest(
            0,
            nvl(l.outstanding_principal_try, 0)
            - nvl(l.collateral_value, 0)
        )                                           as net_exposure_try,

        -- ── Provisions ───────────────────────────────────
        l.provision_rate,
        l.provision_amount                          as provision_amount_try,

        -- Total overdue amounts
        l.total_overdue_amount,
        l.total_late_interest,

        -- ── Branch ───────────────────────────────────────
        l.branch_id,
        l.branch_name,
        l.region_code,
        l.region_name,

        -- ── Risk-weighted assets (simplified) ────────────
        -- Standard BDDK risk weight for retail/corporate NPL is 150%
        round(
            nvl(l.outstanding_principal_try, 0) * 1.50,
            2
        )                                           as risk_weighted_exposure_try,

        trunc(sysdate)                              as classification_date

    from loans l
)

select * from final
