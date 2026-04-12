/*
  stg_card_system__credit_cards
  ══════════════════════════════
  Cleans credit card master from the Card Management System.
  Derives utilization rate and available limit.

  Grain: one row per credit card (kart_id)
*/

with

source as (
    select * from {{ source('card_system', 'kredi_kartlari') }}
),

cleaned as (
    select
        {{ dbt_utils.generate_surrogate_key(['kart_id']) }}
            as card_key,
        kart_id                                 as card_id,
        musteri_id                              as customer_id,

        -- ── PAN — already masked in source ───────────────
        kart_no_masked                          as card_number_masked,

        -- ── Card type ────────────────────────────────────
        case upper(trim(kart_turu))
            when 'KLASIK'     then 'CLASSIC'
            when 'GOLD'       then 'GOLD'
            when 'PLATINUM'   then 'PLATINUM'
            when 'BUSINESS'   then 'BUSINESS'
            when 'UNIVERSITE' then 'UNIVERSITY'
            else 'CLASSIC'
        end                                     as card_type,

        -- ── Limits ───────────────────────────────────────
        nvl(kredi_limiti, 0)                    as credit_limit,
        nvl(mevcut_limit, 0)                    as available_limit,

        -- Used limit
        nvl(kredi_limiti, 0)
            - nvl(mevcut_limit, 0)              as used_limit,

        -- Utilization rate (0–100 %)
        case
            when nvl(kredi_limiti, 0) > 0
            then round(
                (nvl(kredi_limiti, 0) - nvl(mevcut_limit, 0))
                / kredi_limiti * 100,
                2
            )
            else 0
        end                                     as utilization_rate,

        nvl(son_ekstre_tutari, 0)               as last_statement_amount,
        nvl(asgari_odeme_tutari, 0)             as minimum_payment_amount,
        trunc(son_odeme_tarihi)                 as payment_due_date,
        trunc(son_kullanma_tarihi)              as expiry_date,

        -- ── Status ───────────────────────────────────────
        case upper(trim(status_kodu))
            when 'AKTIF'   then 'ACTIVE'
            when 'BLOKELI' then 'BLOCKED'
            when 'IPTAL'   then 'CANCELLED'
            when 'KAYIP'   then 'LOST'
            when 'CALINTI' then 'STOLEN'
            else 'UNKNOWN'
        end                                     as status,

        case when upper(trim(status_kodu)) = 'AKTIF'
             then 1 else 0 end                  as is_active,

        rec_update_dt                           as updated_at

    from source
    where kart_id is not null
)

select * from cleaned
