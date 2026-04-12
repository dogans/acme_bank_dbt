/*
  stg_core_banking__customers
  ═══════════════════════════
  Cleans and standardises raw customer records from the CBS.

  Key transformations:
    - Mask TC Kimlik No (Turkish National ID) — PII protection
    - Translate status/type codes to English
    - Derive customer age, tenure, is_active flag
    - Generate surrogate key

  Grain: one row per customer (musteri_id)
*/

with

source as (
    select * from {{ source('core_banking', 'musteriler') }}
),

cleaned as (
    select
        -- ── Surrogate key ────────────────────────────────
        {{ dbt_utils.generate_surrogate_key(['musteri_id']) }}
            as customer_key,

        -- ── Natural key ──────────────────────────────────
        musteri_id                              as customer_id,

        -- ── Customer type mapping ─────────────────────────
        case musteri_tipi
            when 'BIREYSEL'  then 'RETAIL'
            when 'KURUMSAL'  then 'CORPORATE'
            when 'KOBI'      then 'SME'
            when 'OZEL'      then 'PRIVATE'
            when 'HAZINE'    then 'TREASURY'
            else 'UNKNOWN'
        end                                     as customer_type,

        -- ── PII — mask TC Kimlik No ──────────────────────
        -- Retain last 2 digits only; hash stored separately for de-dup
        case
            when length(trim(tc_kimlik_no)) = 11
            then '***' || substr(trim(tc_kimlik_no), 10, 2)
            else null
        end                                     as tc_id_masked,

        trim(vergi_no)                          as tax_number,

        -- ── Name fields ──────────────────────────────────
        initcap(trim(adi))                      as first_name,
        initcap(trim(soyadi))                   as last_name,
        initcap(trim(adi)) || ' '
            || initcap(trim(soyadi))            as full_name,

        -- ── Dates ────────────────────────────────────────
        trunc(dogum_tarihi)                     as date_of_birth,
        trunc(kayit_tarihi)                     as registration_date,

        -- ── Status mapping ───────────────────────────────
        case status_kodu
            when 'AKTIF'   then 'ACTIVE'
            when 'PASIF'   then 'PASSIVE'
            when 'KAPALI'  then 'CLOSED'
            when 'ASKIDA'  then 'SUSPENDED'
            else 'UNKNOWN'
        end                                     as status,

        sube_id                                 as home_branch_id,

        -- ── Derived flags and metrics ────────────────────
        case when status_kodu = 'AKTIF' then 1 else 0 end
            as is_active,

        case
            when musteri_tipi = 'BIREYSEL' and dogum_tarihi is not null
            then trunc(
                    months_between(trunc(sysdate), trunc(dogum_tarihi)) / 12
                 )
            else null
        end                                     as customer_age_years,

        case
            when kayit_tarihi is not null
            then trunc(
                    months_between(trunc(sysdate), trunc(kayit_tarihi)) / 12
                 )
            else null
        end                                     as years_as_customer,

        -- ── Audit columns ────────────────────────────────
        rec_create_dt                           as created_at,
        rec_update_dt                           as updated_at

    from source
    where musteri_id is not null
)

select * from cleaned
