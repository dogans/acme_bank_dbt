/*
  stg_card_system__card_transactions
  ═══════════════════════════════════
  Cleans credit-card transaction data from the CMS.
  Incremental — merges on card_transaction_id.

  Grain: one row per card transaction (islem_id)
*/

{{
  config(
    materialized         = 'incremental',
    unique_key           = 'card_transaction_id',
    incremental_strategy = var('incremental_strategy'),
    on_schema_change     = 'sync_all_columns',
    tags                 = ['incremental', 'card_system']
  )
}}

with

source as (
    select * from {{ source('card_system', 'kart_islemleri') }}

    {% if is_incremental() %}
    where rec_update_dt > (
        select max(updated_at) from {{ this }}
    )
    {% endif %}
),

cleaned as (
    select
        {{ dbt_utils.generate_surrogate_key(['islem_id']) }}
            as card_transaction_key,
        islem_id                                as card_transaction_id,
        kart_id                                 as card_id,

        cast(islem_tarihi as date)                     as transaction_date,

        -- ── Transaction type ─────────────────────────────
        case upper(trim(islem_turu))
            when 'ALISVERIS'       then 'PURCHASE'
            when 'NAKIT_AVANS'     then 'CASH_ADVANCE'
            when 'IADE'            then 'REFUND'
            when 'TAKSIT_ODEME'    then 'INSTALLMENT_PAYMENT'
            else 'OTHER'
        end                                     as transaction_type,

        -- ── Amounts ──────────────────────────────────────
        abs(tutar)                              as amount,
        upper(trim(para_birimi))               as currency,
        abs(coalesce(try_karsiligi, tutar))          as amount_try,

        coalesce(taksit_sayisi, 1)                   as installment_count,

        -- ── Merchant ─────────────────────────────────────
        {{ proper_case("trim(uye_isyeri_adi)") }}          as merchant_name,
        trim(uye_isyeri_mcc)                   as merchant_category_code,

        -- ── Status ───────────────────────────────────────
        case upper(trim(islem_durumu))
            when 'BASARILI'   then 'SUCCESS'
            when 'IPTAL'      then 'CANCELLED'
            when 'IADE'       then 'REFUNDED'
            when 'BEKLEMEDE'  then 'PENDING'
            else 'UNKNOWN'
        end                                     as status,

        rec_update_dt                           as updated_at

    from source
    where islem_id is not null
      and islem_tarihi is not null
)

select * from cleaned
