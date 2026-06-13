/*
  int_customer_risk_profile
  ══════════════════════════
  Combines credit scores, loan exposure, and card utilisation
  into a single customer-level risk view.

  Composite risk score formula (0–100, higher = better):
    - KKB score component  : kkb_score / 1900 * 40  (40 pts max)
    - Internal score       : internal_score * 0.30   (30 pts max)
    - DPD penalty          : -5 per BDDK group > 1   (up to -20)
    - Card util penalty    : -(util_rate / 100) * 10 (10 pts max)
    → Clamped to [0, 100]

  Grain: one row per customer (latest scores only)
*/

with

scores as (
    select *
    from {{ ref('stg_risk_system__credit_scores') }}
    where is_latest = 1
),

loan_summary as (
    select
        customer_id,
        sum(outstanding_principal)                  as total_loan_exposure_try,
        sum(case when is_npl = 1
                 then outstanding_principal else 0 end)
                                                    as npl_exposure_try,
        max(bddk_group)                             as worst_bddk_group,
        max(days_past_due)                          as max_dpd,
        count(case when status = 'ACTIVE' then 1 end)
                                                    as active_loan_count
    from {{ ref('stg_core_banking__loans') }}
    group by customer_id
),

card_summary as (
    select
        customer_id,
        sum(credit_limit)                           as total_card_limit_try,
        sum(used_limit)                             as total_card_used_try,
        case
            when sum(credit_limit) > 0
            then round(
                sum(used_limit) / sum(credit_limit) * 100,
                2
            )
            else 0
        end                                         as card_utilization_rate
    from {{ ref('stg_card_system__credit_cards') }}
    where is_active = 1
    group by customer_id
),

combined as (
    select
        s.customer_id,

        -- ── Credit scores ────────────────────────────────
        s.kkb_score,
        s.internal_score,
        s.risk_class,
        s.pd_rate,
        s.lgd_rate,
        s.ead_amount                                as total_ead_try,
        s.expected_loss                             as total_expected_loss_try,

        -- ── Loan exposure ────────────────────────────────
        coalesce(ls.total_loan_exposure_try, 0)          as total_loan_exposure_try,
        coalesce(ls.npl_exposure_try, 0)                 as npl_exposure_try,
        coalesce(ls.worst_bddk_group, 1)                 as worst_bddk_group,
        coalesce(ls.max_dpd, 0)                          as max_dpd,
        coalesce(ls.active_loan_count, 0)                as active_loan_count,

        -- ── Card exposure ────────────────────────────────
        coalesce(cs.total_card_limit_try, 0)             as total_card_limit_try,
        coalesce(cs.total_card_used_try, 0)              as total_card_used_try,
        coalesce(cs.card_utilization_rate, 0)            as card_utilization_rate,

        -- ── Composite risk score ─────────────────────────
        greatest(0,
            least(100,
                -- KKB component (40 pts)
                coalesce(s.kkb_score, 950) / 1900.0 * 40
                -- Internal score component (30 pts)
                + coalesce(s.internal_score, 50) * 0.30
                -- BDDK group penalty (-5 per group above 1)
                - greatest(0, coalesce(ls.worst_bddk_group, 1) - 1) * 5
                -- Card utilisation penalty (up to -10 pts)
                - coalesce(cs.card_utilization_rate, 0) / 100.0 * 10
            )
        )                                           as composite_risk_score

    from scores s
    left join loan_summary ls on s.customer_id = ls.customer_id
    left join card_summary  cs on s.customer_id = cs.customer_id
)

select * from combined
