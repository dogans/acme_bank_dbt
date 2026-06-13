/*
  stg_core_banking__accounts
  ══════════════════════════
  Cleans account records. Derives available balance and maps
  Turkish account type / status codes to English.

  Grain: one row per account (hesap_id)
*/

with

source as (
    select * from {{ source('core_banking', 'hesaplar') }}
),

cleaned as (
    select
        -- ── Keys ─────────────────────────────────────────
        {{ dbt_utils.generate_surrogate_key(['hesap_id']) }}
            as account_key,
        hesap_id                                as account_id,
        musteri_id                              as customer_id,
        trim(hesap_no)                          as account_number,

        -- ── Account type ─────────────────────────────────
        case hesap_turu
            when 'VADESIZ'  then 'DEMAND_DEPOSIT'
            when 'VADELI'   then 'TIME_DEPOSIT'
            when 'TASARRUF' then 'SAVINGS'
            when 'DOVIZ'    then 'FOREIGN_CURRENCY'
            when 'ALTIN'    then 'GOLD'
            when 'YATIRIM'  then 'INVESTMENT'
            else 'OTHER'
        end                                     as account_type,

        upper(trim(para_birimi))                as currency,

        -- ── Balances ─────────────────────────────────────
        coalesce(bakiye, 0)                          as balance,
        coalesce(bloke_tutar, 0)                     as blocked_amount,
        coalesce(bakiye, 0) - coalesce(bloke_tutar, 0)   as available_balance,

        -- ── Dates ────────────────────────────────────────
        cast(hesap_acilis_tarihi as date)              as open_date,
        cast(hesap_kapanma_tarihi as date)             as close_date,

        -- ── Status ───────────────────────────────────────
        case status_kodu
            when 'AKTIF'   then 'ACTIVE'
            when 'PASIF'   then 'PASSIVE'
            when 'BLOKELI' then 'BLOCKED'
            when 'KAPALI'  then 'CLOSED'
            else 'UNKNOWN'
        end                                     as status,

        sube_id                                 as branch_id,

        case when status_kodu = 'AKTIF' then 1 else 0 end
            as is_active,

        rec_update_dt                           as updated_at

    from source
    where hesap_id is not null
)

select * from cleaned
