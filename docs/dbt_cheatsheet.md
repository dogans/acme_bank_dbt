# dbt Cheatsheet — Acme Bank

---

## Ortam değişkenleri (her terminalde çalıştır)

```bash
export DBT_ORACLE_USER=DBT_DEV
export DBT_ORACLE_PASSWORD=dip123
export DBT_ORACLE_HOST=localhost
export DBT_ORACLE_SERVICE=XEPDB1
export DBT_PROFILES_DIR=.
```

---

## En sık kullanılan komutlar

### Bağlantı testi
```bash
dbt debug                          # bağlantı + proje config sağlıklı mı?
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

### Compile (SQL'i göster, çalıştırma)
```bash
dbt compile --select dim_customers                  # derlenmiş SQL'i ekrana yaz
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

### Docs
```bash
dbt docs generate                                   # catalog oluştur
dbt docs serve                                      # tarayıcıda aç (localhost:8080)
```

### Lineage (dbt-colibri)
```bash
make lineage                                        # dist/index.html oluştur
```

### Lint
```bash
make lint                                           # SQLFluff ile tüm SQL'i lint'le
sqlfluff lint models/marts/finance/fct_loans.sql    # tek dosya
sqlfluff fix models/marts/finance/fct_loans.sql     # otomatik düzelt
```

### Temizlik
```bash
dbt clean                                           # target/ ve dbt_packages/ sil
dbt deps                                            # paketleri yeniden indir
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
  ORA-00904: "PROVISION_RATE_MIN": invalid identifier
  compiled code at target/run/acme_bank_dbt/models/marts/finance/fct_loans.sql
```
Hata mesajının altındaki `compiled code at ...` satırı sana tam dosya yolunu verir.

### 2. Derlenmiş SQL — `target/run/`
```bash
# Oracle'a gönderilen tam SQL (CREATE TABLE/VIEW wrapper dahil)
cat target/run/acme_bank_dbt/models/marts/finance/fct_loans.sql

# Sadece iş mantığı SQL'i (wrapper yok, debug için daha temiz)
cat target/compiled/acme_bank_dbt/models/marts/finance/fct_loans.sql
```
Derlenmiş SQL'i kopyalayıp SQL Developer veya başka bir Oracle client'ta çalıştırabilirsin.

### 3. dbt log dosyası
```bash
cat logs/dbt.log | tail -100          # son 100 satır
grep "ERROR\|WARN" logs/dbt.log       # sadece hata ve uyarılar
grep "fct_loans" logs/dbt.log         # modele özel satırlar
```

### 4. Debug modu
```bash
dbt run --select fct_loans --log-level debug 2>&1 | grep -E "SQL|ERROR|WARN"
```

### 5. Oracle tarafında son çalışan sorgular
```python
# python - komutunu çalıştır
import oracledb
conn = oracledb.connect(user='DBT_DEV', password='dip123',
    dsn=oracledb.makedsn('localhost', 1521, service_name='XEPDB1'))
cur = conn.cursor()
cur.execute("""
    SELECT sql_text, elapsed_time/1000 as ms
    FROM v$sql
    WHERE parsing_schema_name = 'DBT_DEV'
    AND last_active_time > SYSDATE - 1/24
    ORDER BY last_active_time DESC
    FETCH FIRST 10 ROWS ONLY
""")
for row in cur.fetchall():
    print(f"({row[1]:.0f}ms) {row[0][:300]}\n---")
```

### 6. Test başarısızsa — başarısız satırları gör
```bash
dbt test --select dim_customers --store-failures
# Başarısız satırlar: DEV_ACME_BANK_MARTS.failures__unique_dim_customers__customer_id
```

---

## Yaygın hatalar ve çözümleri

| Hata | Sebep | Çözüm |
|------|-------|-------|
| `ORA-00942: table or view does not exist` | Upstream model çalışmamış / grant yok | `dbt run --select +sorunlu_model` ile upstream'leri de çalıştır |
| `ORA-00904: "X": invalid identifier` | Kolonu olmayan bir şeye referans | `target/compiled/` SQL'ini aç, hangi kolonun eksik olduğunu bul |
| `ORA-12899: value too large` | Seed'de kolon tipi çok kısa | `dbt_project.yml`'de `+column_types` ile genişlet, `dbt seed --full-refresh` çalıştır |
| `ORA-01917: user or role does not exist` | Post-hook'ta referans verilen role/user yok | Oracle'da role/user oluştur |
| `DPY-6001: Service not registered` | Oracle container uyku sonrası durmuş | Bkz. CLAUDE.md → Troubleshooting |
| `Env var required but not provided` | Ortam değişkenleri set edilmemiş | Sayfanın üstündeki export'ları çalıştır |
| `Unable to do partial parsing` | Config değişmiş | Normaldir, `dbt run` devam eder |
| `No changes. Assuming full refresh` | Incremental model ilk kez çalışıyor | Normaldir |

---

## Proje katmanları — hangi sırayla çalışır

```
dbt seed          →  DEV_ACME_BANK_REF_DATA    (CSV referans tablolar)
    ↓
dbt run staging   →  DEV_ACME_BANK_STAGING     (view — source'u clean/cast eder)
    ↓
dbt run intermediate → DEV_ACME_BANK_INTERMEDIATE (view — iş mantığı)
    ↓
dbt run marts     →  DEV_ACME_BANK_MARTS       (table — son kullanıcı tabloları)
```

Hepsini sırayla çalıştırmak için:
```bash
dbt seed && dbt run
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

dbt logları `logs/dbt.log` dosyasına append eder — built-in rotation yoktur, dosya
sınırsız büyür.

### Log seviyesi (CLI flag — `dbt_project.yml`'e girmez)
```bash
dbt run --log-level info            # debug | info | warn | error
dbt run --log-level-file warn       # dosyaya yazılan seviye
dbt run --log-format text           # text | json
```
`dbt_project.yml`'de sadece `log-path: "logs"` tanımlanabilir, diğerleri geçersiz.

### Manuel budama
```bash
make trim-log                        # son 5000 satıra kırp
tail -5000 logs/dbt.log > logs/dbt.log.tmp && mv logs/dbt.log.tmp logs/dbt.log
```

### `make run` otomatik budama
`make run` her çalışmadan önce `trim-log` hedefini tetikler — log 5000 satırı
geçemez.

### Log dosyasında arama
```bash
tail -100 logs/dbt.log                        # son 100 satır
grep "ERROR\|WARN" logs/dbt.log               # sadece hata ve uyarılar
grep "fct_loans" logs/dbt.log                 # modele özel satırlar
grep "Completed" logs/dbt.log                 # run özet satırları
```

### Not
`logs/` dizini `.gitignore`'dadır — log dosyaları repoya commit edilmez.
