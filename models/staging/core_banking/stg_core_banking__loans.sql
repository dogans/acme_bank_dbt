/*
  stg_core_banking__loans
  ═══════════════════════
  Cleans loan master data. Maps BDDK group codes, derives
  provision amounts, NPL flag, and days-to-maturity.

  Grain: one row per loan (kredi_id)
*/

with

source as (
    select * from {{ source('core_banking', 'krediler') }}
),

cleaned as (
    select
        -- ── Keys ─────────────────────────────────────────
        {{ dbt_utils.generate_surrogate_key(['kredi_id']) }}
            as loan_key,
        kredi_id                                as loan_id,
        musteri_id                              as customer_id,

        -- ── Loan type ────────────────────────────────────
        case upper(trim(kredi_turu))
            when 'IHTIYAC'          then 'CONSUMER'
            when 'KONUT'            then 'MORTGAGE'
            when 'TASIT'            then 'AUTO'
            when 'ISLETME'          then 'BUSINESS'
            when 'SPOT'             then 'SPOT'
            when 'ROTATIF'          then 'REVOLVING'
            when 'AKREDITIF'        then 'LETTER_OF_CREDIT'
            when 'TEMINAT_MEKTUBU'  then 'LETTER_OF_GUARANTEE'
            when 'IHRACAT'          then 'EXPORT'
            when 'TARIM'            then 'AGRICULTURE'
            else 'OTHER'
        end                                     as loan_type,

        -- ── Amounts ──────────────────────────────────────
        coalesce(ana_para, 0)                        as principal_amount,
        coalesce(kalan_anapara, 0)                   as outstanding_principal,
        coalesce(faiz_orani, 0)                      as interest_rate,

        -- ── Interest type ────────────────────────────────
        case upper(trim(faiz_turu))
            when 'SABIT'     then 'FIXED'
            when 'DEGISKEN'  then 'VARIABLE'
            else 'FIXED'
        end                                     as interest_type,

        -- ── Dates ────────────────────────────────────────
        cast(vade_tarihi as date)                      as maturity_date,
        cast(kullandirma_tarihi as date)               as disbursement_date,
        cast(son_odeme_tarihi as date)                 as last_payment_date,

        -- ── Risk ─────────────────────────────────────────
        coalesce(gecikme_gunu, 0)                    as days_past_due,
        cast(bddk_grubu as integer)                   as bddk_group,
        coalesce(karsilik_orani, 0)                  as provision_rate,

        -- Provision amount = outstanding * provision rate
        round(
            coalesce(kalan_anapara, 0)
            * coalesce(karsilik_orani, 0) / 100,
            2
        )                                       as provision_amount,

        coalesce(teminat_degeri, 0)                  as collateral_value,

        upper(trim(para_birimi))                as currency,
        sube_id                                 as branch_id,

        -- ── Status ───────────────────────────────────────
        case upper(trim(status_kodu))
            when 'AKTIF'               then 'ACTIVE'
            when 'KAPALI'              then 'CLOSED'
            when 'TAKIP'               then 'NPL'
            when 'YENIDEN_YAPILANDIRMA' then 'RESTRUCTURED'
            else 'UNKNOWN'
        end                                     as status,

        -- ── Derived flags ────────────────────────────────
        case
            when cast(bddk_grubu as integer) >= 3 then 1
            else 0
        end                                     as is_npl,

        case
            when cast(vade_tarihi as date) < {{ today() }} then 1
            else 0
        end                                     as is_matured,

        -- Days until maturity (negative = already matured)
        {{ days_between('cast(vade_tarihi as date)', today()) }}
                                                as days_to_maturity,

        -- Loan-to-value ratio (LTV) — only meaningful when collateral exists
        case
            when coalesce(teminat_degeri, 0) > 0
            then round(
                coalesce(kalan_anapara, 0) / teminat_degeri * 100,
                2
            )
            else null
        end                                     as ltv_ratio,

        rec_update_dt                           as updated_at

    from source
    where kredi_id is not null
)

select * from cleaned
