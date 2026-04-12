/*
  stg_core_banking__loan_payments
  ════════════════════════════════
  Cleans loan payment schedule and actuals.
  Incremental on rec_update_dt.

  Grain: one row per scheduled installment (odeme_id)
*/

{{
  config(
    materialized         = 'incremental',
    unique_key           = 'payment_id',
    incremental_strategy = 'merge',
    on_schema_change     = 'sync_all_columns'
  )
}}

with

source as (
    select * from {{ source('core_banking', 'kredi_odemeleri') }}

    {% if is_incremental() %}
    where rec_update_dt > (
        select max(updated_at) from {{ this }}
    )
    {% endif %}
),

cleaned as (
    select
        -- ── Keys ─────────────────────────────────────────
        {{ dbt_utils.generate_surrogate_key(['odeme_id']) }}
            as payment_key,
        odeme_id                                as payment_id,
        kredi_id                                as loan_id,
        vade_no                                 as installment_number,

        -- ── Dates ────────────────────────────────────────
        trunc(planlanan_odeme_tarihi)           as scheduled_payment_date,
        trunc(gerceklesen_odeme_tarihi)         as actual_payment_date,

        -- ── Amounts ──────────────────────────────────────
        nvl(planlanan_tutar, 0)                 as scheduled_amount,
        nvl(odenen_tutar, 0)                    as paid_amount,
        nvl(anapara_tutari, 0)                  as principal_portion,
        nvl(faiz_tutari, 0)                     as interest_portion,
        nvl(gecikme_faizi, 0)                   as late_interest,

        -- Remaining unpaid
        nvl(planlanan_tutar, 0)
            - nvl(odenen_tutar, 0)              as unpaid_amount,

        -- ── Status ───────────────────────────────────────
        case upper(trim(odeme_durumu))
            when 'BEKLIYOR'      then 'PENDING'
            when 'ODENDI'        then 'PAID'
            when 'KISMI_ODEME'   then 'PARTIAL'
            when 'GECIKTI'       then 'OVERDUE'
            when 'IPTAL'         then 'CANCELLED'
            else 'UNKNOWN'
        end                                     as payment_status,

        -- Days late (NULL if not paid or no delay)
        case
            when gerceklesen_odeme_tarihi is not null
                 and gerceklesen_odeme_tarihi > planlanan_odeme_tarihi
            then trunc(gerceklesen_odeme_tarihi)
                 - trunc(planlanan_odeme_tarihi)
            else null
        end                                     as days_late,

        rec_update_dt                           as updated_at

    from source
    where odeme_id is not null
)

select * from cleaned
