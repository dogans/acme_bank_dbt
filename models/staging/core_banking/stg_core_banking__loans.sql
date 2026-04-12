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
        nvl(ana_para, 0)                        as principal_amount,
        nvl(kalan_anapara, 0)                   as outstanding_principal,
        nvl(faiz_orani, 0)                      as interest_rate,

        -- ── Interest type ────────────────────────────────
        case upper(trim(faiz_turu))
            when 'SABIT'     then 'FIXED'
            when 'DEGISKEN'  then 'VARIABLE'
            else 'FIXED'
        end                                     as interest_type,

        -- ── Dates ────────────────────────────────────────
        trunc(vade_tarihi)                      as maturity_date,
        trunc(kullandirma_tarihi)               as disbursement_date,
        trunc(son_odeme_tarihi)                 as last_payment_date,

        -- ── Risk ─────────────────────────────────────────
        nvl(gecikme_gunu, 0)                    as days_past_due,
        to_number(bddk_grubu)                   as bddk_group,
        nvl(karsilik_orani, 0)                  as provision_rate,

        -- Provision amount = outstanding * provision rate
        round(
            nvl(kalan_anapara, 0)
            * nvl(karsilik_orani, 0) / 100,
            2
        )                                       as provision_amount,

        nvl(teminat_degeri, 0)                  as collateral_value,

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
            when to_number(bddk_grubu) >= 3 then 1
            else 0
        end                                     as is_npl,

        case
            when trunc(vade_tarihi) < trunc(sysdate) then 1
            else 0
        end                                     as is_matured,

        -- Days until maturity (negative = already matured)
        trunc(vade_tarihi) - trunc(sysdate)     as days_to_maturity,

        -- Loan-to-value ratio (LTV) — only meaningful when collateral exists
        case
            when nvl(teminat_degeri, 0) > 0
            then round(
                nvl(kalan_anapara, 0) / teminat_degeri * 100,
                2
            )
            else null
        end                                     as ltv_ratio,

        rec_update_dt                           as updated_at

    from source
    where kredi_id is not null
)

select * from cleaned
