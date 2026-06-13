# dbt Cheatsheet — Acme Bank

Bu proje **DuckDB varsayılan** olacak şekilde çoklu-veritabanı çalışır
(DuckDB / Postgres / SQL Server / Oracle). DuckDB hiçbir kurulum istemez.

---

## Hızlı başlangıç (DuckDB — sıfır kurulum)

```bash
python -m venv myenv && source myenv/bin/activate   # sanal ortam (bir kez)
pip install -r requirements.txt
dbt deps
python -m db.generator.cli          # sentetik kaynak veriyi üret + yükle
dbt seed                            # referans CSV'leri yükle
dbt build                           # run + snapshot + test (DAG sırasıyla)
```

### Hedef (veritabanı) seçimi

```bash
dbt build                           # duckdb (varsayılan)
make db-up TARGET=postgres          # ilgili konteyneri kaldır (sadece o DB)
dbt build --target postgres         # make db-up TARGET=sqlserver / oracle
dbt build --target sqlserver
dbt build --target oracle
```

> `make db-up` artık `TARGET`'a göre **tek** DB kaldırır. İkisi birden için
> `make db-up-all`; durdurmak için `make db-down`.

DuckDB için ortam değişkeni gerekmez. Diğer hedefler için değerler `.env`'den
gelir (`.env.example`'a bak); varsayılanlar `docker-compose.yml` ile uyumludur.

---

## En sık kullanılan komutlar

### Bağlantı testi
```bash
dbt debug                          # bağlantı + proje config sağlıklı mı?
```

### Veri üretimi (bu projeye özel — kaynak ODS verisi)
```bash
python -m db.generator.cli                          # duckdb, 2000 müşteri
python -m db.generator.cli --target postgres --customers 5000
```

### Seed (referans CSV'ler)
```bash
dbt seed                           # değişen seed'leri yükle
dbt seed --full-refresh            # tüm seed tabloları sıfırdan yeniden oluştur
dbt seed --select branch_regions   # tek seed
```

### Run (model çalıştırma)
```bash
dbt run --select stg_core_banking__customers        # tek model
dbt run --select staging                            # klasör / tag
dbt run --select intermediate                       # intermediate katmanı
dbt run --select marts                              # tüm mart'lar
dbt run --select +dim_customers                     # dim_customers + tüm upstream'leri
dbt run --select dim_customers+                     # dim_customers + tüm downstream'leri
dbt run --select +dim_customers+                    # hem upstream hem downstream
dbt run --select tag:regulatory                     # tag ile seçim
dbt run --select path:models/marts/finance          # klasör yolu ile seçim
dbt run --full-refresh                              # incremental modelleri sıfırla
dbt run --full-refresh --select fct_transactions    # tek incremental'ı sıfırla
```

### Build (seed + run + snapshot + test — hepsi DAG sırasıyla)
```bash
dbt build                                           # tüm proje
dbt build --select +dim_customers                   # model + upstream + testleri
dbt build --exclude tag:regulatory                  # regülasyon hariç
```

### Compile (SQL'i göster, çalıştırma)
```bash
dbt compile --select dim_customers                  # derlenmiş SQL'i üret
cat target/compiled/acme_bank_dbt/models/marts/customer/dim_customers.sql
```

### Test
```bash
dbt test                                            # tüm testler
dbt test --select dim_customers                     # modele ait testler
dbt test --select source:core_banking               # source testleri
dbt test --select tag:regulatory                    # tag ile
dbt test --store-failures                           # başarısız satırları tabloya yaz
```

### Show (data preview)
```bash
dbt show --select dim_customers                     # ilk 5 satır
dbt show --select dim_customers --limit 20          # ilk 20 satır
```

### Snapshot
```bash
dbt snapshot                                        # tüm snapshot'lar
dbt snapshot --select snap_customers                # tek snapshot
```

### Source freshness
```bash
dbt source freshness                                # source tablolar güncel mi?
```

### Docs (dbt'nin kendi dokümanı)
```bash
dbt docs generate                  # target/'a 3 dosya üretir:
#   target/manifest.json  -> proje grafiği: açıklama, derlenmiş SQL, testler, bağımlılık
#   target/catalog.json   -> DB'den sütun tipleri/istatistikleri
#   target/index.html     -> gezilebilir doküman SİTESİ (serve gerekir)

dbt docs serve                     # http://localhost:8080 açar
dbt docs serve --port 8081         # 8080 doluysa (örn. Airflow) farklı port
```
> **Tuzak 1:** `target/index.html`'i çift tıklamak çoğu zaman BOŞ açar — site,
> json'ları `fetch` ile yükler ve tarayıcı yerel dosyada buna izin vermez.
> Bu yüzden `dbt docs serve` (mini web sunucu) şarttır.
> **Tuzak 2:** `[Errno 48] Address already in use` → port dolu; `--port 8081` ver.
> 8080'i kim tutuyor: `lsof -nP -iTCP:8080 -sTCP:LISTEN` veya `docker ps | grep 8080`.

### json'ları elle okumak (jq)
```bash
# Bir modelin açıklaması + bağımlılıkları + materialization
jq '.nodes["model.acme_bank_dbt.dim_customers"]
    | {name, description, depends_on: .depends_on.nodes, mat: .config.materialized}' \
  target/manifest.json

# Bir modelin sütun tipleri (catalog.json — DB'den)
jq -r '.nodes["model.acme_bank_dbt.dim_customers"].columns[]
    | "\(.name)\t\(.type)"' target/catalog.json
```

### Column-level lineage (dbt-colibri)
```bash
make lineage                       # dbt compile + docs generate + colibri -> dist/index.html
open dist/index.html               # SELF-CONTAINED — çift tıklamayla açılır, serve İSTEMEZ
```
> **dbt docs vs colibri:** İkisi de aynı `manifest.json` + `catalog.json`'dan
> beslenir. dbt docs = **node-seviyesi** (serve gerekir); colibri = **kolon-seviyesi**
> lineage (tek dosya, doğrudan açılır). Bir kolonun kaynaktan rapora yolunu izlemek
> için colibri panosu daha iyidir.

### Lint & Python testleri
```bash
make lint                                           # sqlfluff (SQL) + ruff (Python)
make lint-sql                                       # sadece SQL
sqlfluff lint models/ --dialect duckdb --templater dbt
sqlfluff fix  models/marts/finance/fct_loans.sql --dialect duckdb --templater dbt
pytest -m "not performance"                         # veri üreticisi testleri
```

### Temizlik
```bash
dbt clean                                           # target/ ve dbt_packages/ sil
dbt deps                                            # paketleri yeniden indir
make clean                                          # target/dist/duckdb/cache hepsini sil
```

---

## Model seçim syntax'ı (--select)

| Syntax | Anlamı |
|--------|--------|
| `model_adi` | Sadece o model |
| `+model_adi` | Model + tüm upstream bağımlılıkları |
| `model_adi+` | Model + tüm downstream bağımlılıkları |
| `+model_adi+` | Her iki yön |
| `staging` | `models/staging/` altındaki her şey |
| `path:models/marts/finance` | Klasör yolu |
| `tag:regulatory` | Tag ile |
| `source:core_banking` | Source tabloları |
| `*` | Her şey |
| `model_a model_b` | Birden fazla model (boşlukla) |

### Exclude ile birleştirme
```bash
dbt run --select marts --exclude fct_transactions  # fct_transactions hariç tüm mart'lar
```

---

## Hata durumunda nereye bakılır

### 1. Terminal çıktısı
```
Failure in model fct_loans
  Catalog Error: Table with name stg_core_banking__loans does not exist!
  compiled code at target/run/acme_bank_dbt/models/marts/finance/fct_loans.sql
```
Hata mesajının altındaki `compiled code at ...` satırı sana tam dosya yolunu verir.

### 2. Derlenmiş SQL — `target/`
```bash
# Veritabanına gönderilen tam SQL (CREATE TABLE/VIEW wrapper dahil)
cat target/run/acme_bank_dbt/models/marts/finance/fct_loans.sql

# Sadece iş mantığı SQL'i (wrapper yok, debug için daha temiz)
cat target/compiled/acme_bank_dbt/models/marts/finance/fct_loans.sql
```
Derlenmiş SQL'i kopyalayıp ilgili veritabanı client'ında çalıştırabilirsin.

### 3. dbt log dosyası
```bash
tail -100 logs/dbt.log                # son 100 satır
grep "ERROR\|WARN" logs/dbt.log       # sadece hata ve uyarılar
grep "fct_loans" logs/dbt.log         # modele özel satırlar
```

### 4. Debug modu
```bash
dbt run --select fct_loans --log-level debug 2>&1 | grep -E "SQL|ERROR|WARN"
```

### 5. Üretilen veriye doğrudan bakmak (DuckDB)
```python
# python - komutunu çalıştır
import duckdb
con = duckdb.connect("db/acme_bank.duckdb")

# Ham kaynak
print(con.execute('select count(*) from "CBS_RAW".musteriler').fetchone())

# Bir modelin çıktısı (duckdb varsayılan şema öneki: MAIN_<katman>)
print(con.execute("select * from MAIN_MARTS.fct_loans limit 5").fetchdf())
```
Postgres'te: `psql -h localhost -p 5433 -U acme -d acme_bank` ve şema öneki
`PUBLIC_<katman>` (ör. `PUBLIC_MARTS.fct_loans`).

### 6. Test başarısızsa — başarısız satırları gör
```bash
dbt test --select dim_customers --store-failures
# Başarısız satırlar dbt_test__audit şemasında bir tabloya yazılır
```

---

## Yaygın hatalar ve çözümleri

| Hata | Sebep | Çözüm |
|------|-------|-------|
| `Catalog Error: Table ... does not exist` (DuckDB) | Upstream model/seed çalışmamış | `dbt build --select +sorunlu_model` ile upstream'leri de çalıştır; seed'i unutma |
| `Binder Error: column ... not found` | Olmayan bir kolona referans | `target/compiled/` SQL'ini aç, eksik kolonu bul |
| `function round(double precision, integer) does not exist` (Postgres) | Tutar `double` olmuş | İlgili seed kolonunu `numeric`'e sabitle (`dbt_project.yml > seeds`) |
| Yüzde hesabı yanlış (ör. %150 yerine %100) | Postgres'te tamsayı bölmesi (`150/100=1`) | Oran seed'ini `numeric` yap ya da `100.0`'a böl |
| `another transaction has altered this table` (DuckDB) | Incremental yarım kalmış | `dbt build --full-refresh` |
| `Env var required but not provided` | Hedefin ortam değişkenleri set edilmemiş | `.env`'i doldur ya da DuckDB hedefini kullan |
| `Unable to do partial parsing` | Config değişmiş | Normaldir, `dbt` devam eder |
| `No changes. Assuming full refresh` | Incremental model ilk kez çalışıyor | Normaldir |
| `dbt docs serve`: `[Errno 48] Address already in use` | 8080 portu dolu (örn. Airflow) | `dbt docs serve --port 8081` |
| `dbt docs` sitesi boş açılıyor | `index.html`'i çift tıkladın (fetch engelli) | `dbt docs serve` ile aç (mini sunucu) |
| `bad interpreter: .../python3: no such file` | venv klasörü taşınmış/yeniden adlandırılmış | venv'i yeniden kur: `rm -rf myenv && python -m venv myenv && pip install -r requirements.txt` |
| Oracle: `schema/user does not exist` | Generator Oracle user'ı oluşturmaz | `CBS_RAW/CMS_RAW/RISK_RAW` user'larını önceden aç |

---

## Proje katmanları — hangi sırayla çalışır

```
python -m db.generator.cli  →  CBS_RAW / CMS_RAW / RISK_RAW   (ham ODS tabloları)
    ↓
dbt seed          →  *_REF_DATA        (CSV referans tablolar)
    ↓
dbt run staging   →  *_STAGING         (view — kaynağı clean/cast eder)
    ↓
dbt run intermediate → *_INTERMEDIATE  (view — iş mantığı)
    ↓
dbt run marts     →  *_MARTS           (table — son kullanıcı tabloları)
```

Şema öneki hedefe göre değişir: DuckDB'de `MAIN_`, Postgres'te `PUBLIC_`,
prod'da öneksiz (bkz. `macros/generate_schema_name.sql`). Hepsini sırayla
çalıştırmak için:
```bash
dbt seed && dbt run        # ya da tek komutta: dbt build
```

---

## Faydalı kısayollar

```bash
# Sadece değişen modeller (state karşılaştırması)
dbt run --select state:modified                    # son run'dan bu yana değişenler

# Modelin bağımlılıklarını göster
dbt ls --select +dim_customers --output path

# Tüm modelleri listele
dbt ls --resource-type model

# Incremental modeli zorla sıfırla
dbt run --select fct_transactions --full-refresh

# Tek model çalıştır + testlerini hemen ardından koştur
dbt build --select dim_customers                   # run + test birlikte
```

---

## Log yönetimi

dbt logları `logs/dbt.log` dosyasına append eder — built-in rotation yoktur.

### Log seviyesi (CLI flag — `dbt_project.yml`'e girmez)
```bash
dbt run --log-level info            # debug | info | warn | error
dbt run --log-format text           # text | json
```

### Manuel budama
```bash
tail -5000 logs/dbt.log > logs/dbt.log.tmp && mv logs/dbt.log.tmp logs/dbt.log
```

### Arama
```bash
grep "ERROR\|WARN" logs/dbt.log               # sadece hata ve uyarılar
grep "Completed" logs/dbt.log                 # run özet satırları
```

`logs/` dizini `.gitignore`'dadır — log dosyaları repoya commit edilmez.
