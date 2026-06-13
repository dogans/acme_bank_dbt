/*
  stg_risk_system__credit_scores
  ══════════════════════════════
  Cleans credit score records. Calculates Expected Loss (EL)
  and flags the latest score per customer.

  Grain: one row per customer per score date (skor_id)
*/

with

source as (
    select * from {{ source('risk_system', 'kredi_skorlari') }}
),

with_el as (
    select
        {{ dbt_utils.generate_surrogate_key(['skor_id']) }}
            as credit_score_key,
        skor_id                                 as score_id,
        musteri_id                              as customer_id,
        cast(hesaplama_tarihi as date)                 as score_date,

        -- ── KKB / Findeks score (0–1900) ─────────────────
        case
            when kkb_skoru between 0 and 1900 then kkb_skoru
            else null
        end                                     as kkb_score,

        -- ── Internal score (0–100) ────────────────────────
        case
            when ic_skor between 0 and 100 then ic_skor
            else null
        end                                     as internal_score,

        -- ── IRB Parameters ───────────────────────────────
        case
            when pd_orani between 0 and 1 then pd_orani
            else null
        end                                     as pd_rate,

        case
            when lgd_orani between 0 and 1 then lgd_orani
            else null
        end                                     as lgd_rate,

        coalesce(ead_tutari, 0)                      as ead_amount,

        -- Expected Loss = PD * LGD * EAD
        -- Cast the PD*LGD product to a bounded numeric first: three raw decimals
        -- multiplied together blow past DuckDB's DECIMAL(38) width even though
        -- the values are small. Bounded numeric keeps it exact and portable.
        round(
            cast(coalesce(pd_orani, 0) * coalesce(lgd_orani, 0) as {{ dbt.type_numeric() }})
            * coalesce(ead_tutari, 0),
            2
        )                                       as expected_loss,

        upper(trim(risk_sinifi))               as risk_class

    from source
    where skor_id is not null
),

with_latest_flag as (
    select
        w.*,
        case
            when row_number() over (
                partition by customer_id
                order by score_date desc
            ) = 1 then 1 else 0
        end                                     as is_latest
    from with_el w
)

select * from with_latest_flag
