# Sıfırdan Bir dbt Projesi — Nasıl Kurulur, Hangi Klasör Ne İşe Yarar

Bu dosya, "hazır gelen bu repoyu" bir kenara koyup **dbt'yi sıfırdan kursaydık
ne yapardık, neye dikkat ederdik** sorusunun cevabıdır. Her bölümde önce genel
fikir, sonra bu reponun karşılık gelen dosyası gösterilir.

---

## 0. Önce zihinsel model: dbt aslında ne yapar?

dbt **SQL `SELECT` yazarsın, dbt onu veritabanında `CREATE TABLE/VIEW`'a çevirir.**
Hepsi bu. Sihir, etrafındaki disiplinde:

- Her model tek bir `select` sorgusudur → dbt onu bir tablo/view'e materialize eder.
- Modeller birbirine `{{ ref('baska_model') }}` ile bağlanır → dbt bundan bir
  **DAG (bağımlılık grafiği)** çıkarır ve doğru sırayla çalıştırır.
- Ham kaynaklar `{{ source(...) }}` ile tanımlanır.
- Testler, dokümantasyon, snapshot'lar, seed'ler hep aynı proje içinde yaşar.

> dbt = "SQL + yazılım mühendisliği disiplini" (versiyon kontrolü, test, CI, modülerlik).

---

## 1. Kurulum ve iskelet (`dbt init`)

```bash
python -m venv myenv && source myenv/bin/activate
pip install dbt-duckdb          # adapter = hangi veritabanı (duckdb en kolayı)
dbt init acme_bank              # iskeleti üretir
```

`dbt init` sana boş bir proje verir. Gerçek bir projede bu iskeleti aşağıdaki
yapıya doğru büyütürsün. **Önemli kavram: adapter.** dbt çekirdeği veritabanını
bilmez; `dbt-duckdb`, `dbt-postgres`, `dbt-snowflake`, `dbt-oracle`... her biri o
veritabanına özgü SQL'i üretir. (Bu repo tek kod tabanıyla 4 adapter destekler —
`macros/cross_db.sql`'e bak.)

---

## 2. İki kritik dosya: `dbt_project.yml` ve `profiles.yml`

### `dbt_project.yml` — projenin anayasası (repoda mevcut)
Klasör yolları, materializasyon varsayılanları, tag'ler, şema isimleri, değişkenler.

```yaml
name: "acme_bank_dbt"
profile: "acme_bank"            # hangi profili (bağlantıyı) kullanacağı
models:
  acme_bank_dbt:
    staging:   { +materialized: view }     # staging hep view
    marts:     { +materialized: table }    # mart'lar hep table
vars:
  incremental_strategy: "delete+insert"    # her yerde çalışan strateji
```

### `profiles.yml` — bağlantı bilgisi (repoda mevcut)
Hangi veritabanına, hangi kullanıcıyla bağlanılacağı. **Sırlar buraya yazılmaz**,
`env_var()` ile dışarıdan gelir. Bu repoda `profiles.yml` sırsız (sadece
`env_var`) olduğu için commit'lenebilir; DuckDB hedefi hiç kurulum istemez.

> **Dikkat:** Gerçek şifreler asla repoya girmez. `.env` gitignore'dadır.

---

## 3. Klasör klasör: hangi dizin ne işe yarar

| Klasör / dosya | Ne işe yarar | Bu repodaki örnek |
|----------------|--------------|-------------------|
| `models/` | Tüm `SELECT`'ler (asıl iş) | staging / intermediate / marts |
| `models/sources.yml` | Ham tabloların tanımı + freshness + testleri | CBS_RAW, CMS_RAW, RISK_RAW |
| `models/staging/` | Ham veriyi **temizle/yeniden adlandır/cast/maskeleme** (view) | `stg_core_banking__customers` |
| `models/intermediate/` | İş mantığı, kaynaklar-arası birleştirme (view) | `int_loan_performance` |
| `models/marts/` | Son kullanıcıya hazır tablolar (dim/fact/rapor) | `dim_customers`, `fct_loans` |
| `models/_*__models.yml` | Modellerin açıklaması + sütun testleri | `_finance__models.yml` |
| `models/_exposures.yml` | Modeli **kim tüketiyor** (pano, rapor) — lineage'ı tamamlar | BDDK sunumu |
| `seeds/` | Az değişen referans CSV'ler (kur, eşik, oran) | `currency_codes.csv` |
| `snapshots/` | SCD Type 2 — bir kaydın zaman içindeki değişimi | `snap_loan_status` |
| `tests/` | Tekil (singular) testler — 0 satır dönerse geçer | `assert_*.sql` |
| `macros/` | Tekrar eden SQL parçaları (Jinja fonksiyonları) | `cross_db.sql`, `utils.sql` |
| `analyses/` | Çalıştırılmayan ad-hoc sorgular (derlenir, elle koşulur) | `nim_trend.sql` |
| `target/` | dbt'nin ürettiği derlenmiş SQL + manifest (gitignore) | — |
| `dbt_packages/` | `dbt deps` ile inen paketler (gitignore) | `dbt_utils` |
| `packages.yml` | Bağımlı paketler | `dbt_utils`, `codegen` |

---

## 4. Doğru kurulum sırası (greenfield bir projede)

Sıfırdan kurarken **aşağıdan yukarı**, küçük adımlarla ilerle. Büyük bir modeli
bir kerede yazmak en sık yapılan hata.

1. **Kaynakları tanımla** → `sources.yml`. Ham tabloları, PK testlerini ve
   `freshness`'i yaz. (`{{ source('core_banking','musteriler') }}`)
2. **Staging katmanı** → her ham tablo için **birebir** bir `stg_` modeli.
   Sadece temizle: rename, cast, kod çevirisi, PII maskeleme. İş mantığı **yok**.
   1 staging = 1 kaynak tablo.
3. **Intermediate** → birden fazla staging'i birleştiren, ağır aggregasyon yapan
   ara view'lar. Mart'ları sadeleştirmek için.
4. **Marts** → `dim_` (boyut) ve `fct_` (olgu) tabloları; iş kullanıcısının
   gördüğü katman. `table` olarak materialize edilir.
5. **Her modele YAML + test** → `unique`, `not_null`, `accepted_values`,
   `relationships`. Önce YAML/test, sonra SQL yazmak iyi alışkanlıktır.
6. **Seeds / snapshots / exposures** → ihtiyaç oldukça ekle.
7. **CI + lint** → `sqlfluff`, `dbt build`, pre-commit.

```bash
dbt seed && dbt run && dbt test     # ya da hepsi birden:
dbt build                           # seed+run+snapshot+test, DAG sırasıyla
```

---

## 5. İsimlendirme ve katman felsefesi (neden böyle?)

| Desen | Örnek | Katman |
|-------|-------|--------|
| `stg_<kaynak>__<varlık>` | `stg_core_banking__customers` | Staging |
| `int_<açıklama>` | `int_loan_performance` | Intermediate |
| `dim_<varlık>` / `fct_<olay>` | `dim_customers` / `fct_loans` | Mart |
| `rpt_<regülatör>_<konu>` | `rpt_bddk_npl` | Rapor |
| `snap_<varlık>` | `snap_customers` | Snapshot |

**Neden 3 katman?** Tek dev sorgu yerine katmanlamak:
- **Yeniden kullanım**: staging'i 5 mart paylaşır, mantık tek yerde.
- **Test edilebilirlik**: her katman ayrı test edilir.
- **Okunabilirlik**: her dosya tek bir işi yapar (staging temizler, mart birleştirir).

---

## 6. Bilmen gereken dbt kavramları (kısa kısa)

- **Materialization**: `view` (ucuz, her zaman güncel), `table` (hızlı sorgu),
  `incremental` (büyük tablolarda sadece yeniyi işle), `ephemeral` (CTE gibi).
- **`ref` ve `source`**: bağımlılığı bunlar kurar — asla tablo adını elle yazma.
- **Jinja + macro**: SQL içinde `{{ }}` ile programlama; tekrar eden mantığı
  macro'ya çıkar (DRY). Bu repoda dialect farkları `cross_db.sql` macrolarında.
- **Testler**: generic (YAML: `unique`/`not_null`/...) ve singular (`tests/*.sql`,
  0 satır = geçti).
- **Seeds**: küçük, elle bakımlı CSV referans verisi (`dbt seed`).
- **Snapshots**: kaynaktaki bir satır değiştiğinde tarihçeyi saklar (SCD2).
- **Sources + freshness**: ham veri ne kadar bayat? `dbt source freshness`.
- **Exposures**: modeli tüketen pano/raporu DAG'a dahil eder.

---

## 7. Nelere dikkat etmeli (sık yapılan hatalar)

- **Tablo adını elle yazma** → her zaman `ref()`/`source()`. Yoksa DAG bozulur.
- **Staging'e iş mantığı koyma** → staging sadece temizler; join/aggregasyon
  intermediate/mart'a aittir.
- **`dbt run` (select'siz) production'da** → büyük incremental tabloları tetikler.
  Geliştirirken `--select` kullan.
- **Sihirli sayı / sabit kodlama** → kur, oran, eşik gibi değerleri `seed` veya
  `var`'a koy (bu repoda kurlar `currency_codes`, eşikler `vars`).
- **PII'yi modele sızdırma** → kimlik no staging'de maskelenir, mart'a geçmez.
- **Dialect'e gömülme** → `nvl`, `sysdate` gibi tek-veritabanı fonksiyonlarını
  doğrudan yazma; macro katmanından geçir (taşınabilirlik).
- **Test yazmamak** → en azından her anahtar sütununa `unique`+`not_null`.
- **Incremental'da lookback unutmak** → geç gelen kayıtlar kaçar.

---

## 8. "Kendin kur" — minimal yürüyüş (DuckDB ile)

```bash
mkdir mini_dbt && cd mini_dbt
python -m venv .venv && source .venv/bin/activate
pip install dbt-duckdb
dbt init shop                 # profiles'da type: duckdb, path: shop.duckdb seç
cd shop

# 1) seed ekle: seeds/customers.csv  ->  dbt seed
# 2) source tanımla: models/staging/_sources.yml
# 3) staging yaz: models/staging/stg_customers.sql  ->  select ... from {{ source(...) }}
# 4) mart yaz: models/marts/dim_customers.sql       ->  select ... from {{ ref('stg_customers') }}
# 5) test ekle: models/marts/_marts.yml             ->  unique + not_null
dbt build                     # hepsini DAG sırasıyla çalıştırır
dbt docs generate && dbt docs serve   # lineage'ı tarayıcıda gör
```

Bu 5 adımı yapınca dbt'nin %80'ini görmüş olursun. Gerisi (incremental, snapshot,
macro, CI) bu temelin üzerine eklenir.

---

## 9. Bu repoyla mı öğrenmeli, dbt'nin resmi tutorial'ıyla mı?

**İkisi farklı işe yarar — sıralı kullan:**

1. **Önce dbt'nin resmi quickstart'ı** (`jaffle_shop`, duckdb/BigQuery ile).
   Mekaniği öğretir: `ref`, `source`, `dbt run/test/build`, materialization.
   Küçük ve adım adım — "nasıl çalışır"ı buradan öğren.
2. **Sonra bu repo** "iyi bir proje neye benzer" referansıdır. Katmanlama,
   isimlendirme, test stratejisi, CI, snapshot, regülasyon mantığı, cross-db
   tasarım — gerçek bir projenin **varış noktasını** gösterir.
3. **En sonunda bu repoyu değiştir**: bir mart ekle, bir test kır-düzelt, bir
   modeli incremental'a çevir. Öğrenmek "okumakla" değil "ellemekle" olur.

**Bu repo "çok mu hazır sunuyor?"** — Evet, bilinçli olarak. Bu bir **bitmiş
referans paket**; ilk temas için fazla gelebilir (tek seferde 27 model, 4 DB,
regülasyon). Risk: *cargo-cult* — neden öyle yapıldığını anlamadan kopyalamak.
Bu yüzden öneri:

> **Resmi tutorial = mekaniği sıfırdan kur (anlamak için).
> Bu repo = bitmiş örneği oku ve kurcala (iyi pratiği görmek için).**

İkisini birleştirince hem "nasıl"ı hem "ne iyi görünür"ü öğrenirsin. Sadece hazır
repoyu okumak, sadece tutorial yapmaktan daha geniş ama daha az "kas hafızası"
verir; sadece tutorial yapmak sağlam temel verir ama gerçek-dünya desenlerini
göstermez. **En doğrusu: tutorial ile kur, bu repo ile olgunlaş.**
