/*
  stg_core_banking__branches
  ══════════════════════════
  Cleans branch master data. Joins region labels from seed.

  Grain: one row per branch (sube_id)
*/

with

source as (
    select * from {{ source('core_banking', 'subeler') }}
),

branch_regions as (
    select * from {{ ref('branch_regions') }}
),

cleaned as (
    select
        {{ dbt_utils.generate_surrogate_key(['s.sube_id']) }}
            as branch_key,
        s.sube_id                               as branch_id,
        trim(s.sube_kodu)                       as branch_code,
        initcap(trim(s.sube_adi))               as branch_name,
        trim(s.bolge_kodu)                      as region_code,
        br.region_name                          as region_name,
        s.il_kodu                               as province_code,
        initcap(trim(s.ilce))                   as district,
        trim(s.adres)                           as address,
        trunc(s.acilis_tarihi)                  as open_date,

        case upper(trim(s.status_kodu))
            when 'AKTIF'         then 'ACTIVE'
            when 'KAPALI'        then 'CLOSED'
            when 'GECICI_KAPALI' then 'TEMP_CLOSED'
            else 'UNKNOWN'
        end                                     as status,

        case when upper(trim(s.status_kodu)) = 'AKTIF'
             then 1 else 0 end                  as is_active,

        s.rec_update_dt                         as updated_at

    from source s
    left join branch_regions br
        on trim(s.bolge_kodu) = trim(br.region_code)
    where s.sube_id is not null
)

select * from cleaned
