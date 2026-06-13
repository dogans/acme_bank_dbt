/*
  stg_core_banking__transactions
  ══════════════════════════════
  Cleans transaction records. Incremental — loads only rows
  updated since the last run, using rec_update_dt.

  Grain: one row per transaction (islem_id)
*/

{{
  config(
    materialized        = 'incremental',
    unique_key          = 'transaction_id',
    incremental_strategy = var('incremental_strategy'),
    on_schema_change    = 'sync_all_columns',
    tags                = ['incremental', 'high_volume']
  )
}}

with

source as (
    select * from {{ source('core_banking', 'islemler') }}

    {% if is_incremental() %}
    -- Only fetch rows modified since the last load
    where rec_update_dt > (
        select max(updated_at)
        from {{ this }}
    )
    {% endif %}
),

cleaned as (
    select
        -- ── Keys ─────────────────────────────────────────
        {{ dbt_utils.generate_surrogate_key(['islem_id']) }}
            as transaction_key,
        islem_id                                as transaction_id,
        hesap_id                                as account_id,

        -- ── Transaction type ─────────────────────────────
        upper(trim(islem_turu))                 as transaction_type,

        -- ── Dates ────────────────────────────────────────
        cast(islem_tarihi as date)                     as transaction_date,
        cast(valor_tarihi as date)                     as value_date,

        -- ── Amounts ──────────────────────────────────────
        tutar                                   as amount,
        upper(trim(para_birimi))                as currency,
        try_karsiligi                           as amount_try,

        -- ── Metadata ─────────────────────────────────────
        trim(aciklama)                          as description,
        trim(karsit_hesap_no)                   as counterpart_account_no,

        -- ── Channel mapping ──────────────────────────────
        case upper(trim(kanal_kodu))
            when 'SUBE'        then 'BRANCH'
            when 'ATM'         then 'ATM'
            when 'INTERNET'    then 'INTERNET'
            when 'MOBIL'       then 'MOBILE'
            when 'CALL_CENTER' then 'CALL_CENTER'
            when 'SWIFT'       then 'SWIFT'
            when 'INTERNAL'    then 'INTERNAL'
            else 'OTHER'
        end                                     as channel,

        -- ── Derived flags ────────────────────────────────
        case when tutar < 0 then 1 else 0 end  as is_debit,
        case when tutar > 0 then 1 else 0 end  as is_credit,

        rec_update_dt                           as updated_at

    from source
    where islem_id is not null
      and islem_tarihi is not null
      and tutar is not null
)

select * from cleaned
