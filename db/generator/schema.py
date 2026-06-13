"""SQLAlchemy Core definitions of the raw ODS source tables.

One MetaData object holds every raw table across the three source schemas
(CBS_RAW, CMS_RAW, RISK_RAW). Generic column types keep the DDL portable across
DuckDB, PostgreSQL, SQL Server, and Oracle. Table and column names are
lower-case to match `models/sources.yml`; schema names are upper-case to match
the `schema:` entries there.
"""
from __future__ import annotations

from sqlalchemy import (
    Column,
    Date,
    DateTime,
    Integer,
    MetaData,
    Numeric,
    String,
    Table,
)

CBS_RAW = "CBS_RAW"
CMS_RAW = "CMS_RAW"
RISK_RAW = "RISK_RAW"
SCHEMAS = (CBS_RAW, CMS_RAW, RISK_RAW)

metadata = MetaData()


def _money(precision: int = 18) -> Numeric:
    return Numeric(precision, 2)


subeler = Table(
    "subeler", metadata,
    Column("sube_id", Integer, primary_key=True, autoincrement=False),
    Column("sube_kodu", String(10), nullable=False),
    Column("sube_adi", String(100), nullable=False),
    Column("bolge_kodu", String(30)),
    Column("il_kodu", Integer),
    Column("ilce", String(50)),
    Column("adres", String(200)),
    Column("acilis_tarihi", Date),
    Column("status_kodu", String(20)),
    Column("rec_update_dt", DateTime),
    schema=CBS_RAW,
)

musteriler = Table(
    "musteriler", metadata,
    Column("musteri_id", Integer, primary_key=True, autoincrement=False),
    Column("musteri_tipi", String(20), nullable=False),
    Column("tc_kimlik_no", String(11)),
    Column("vergi_no", String(10)),
    Column("adi", String(100), nullable=False),
    Column("soyadi", String(100)),
    Column("dogum_tarihi", Date),
    Column("kayit_tarihi", Date, nullable=False),
    Column("status_kodu", String(20)),
    Column("sube_id", Integer),
    Column("rec_create_dt", DateTime),
    Column("rec_update_dt", DateTime),
    schema=CBS_RAW,
)

hesaplar = Table(
    "hesaplar", metadata,
    Column("hesap_id", Integer, primary_key=True, autoincrement=False),
    Column("musteri_id", Integer, nullable=False),
    Column("hesap_no", String(26), nullable=False),
    Column("hesap_turu", String(20), nullable=False),
    Column("para_birimi", String(3), nullable=False),
    Column("bakiye", _money()),
    Column("bloke_tutar", _money()),
    Column("hesap_acilis_tarihi", Date, nullable=False),
    Column("hesap_kapanma_tarihi", Date),
    Column("status_kodu", String(20)),
    Column("sube_id", Integer),
    Column("rec_update_dt", DateTime),
    schema=CBS_RAW,
)

islemler = Table(
    "islemler", metadata,
    Column("islem_id", Integer, primary_key=True, autoincrement=False),
    Column("hesap_id", Integer, nullable=False),
    Column("islem_turu", String(20), nullable=False),
    Column("islem_tarihi", Date, nullable=False),
    Column("valor_tarihi", Date),
    Column("tutar", _money(), nullable=False),
    Column("para_birimi", String(3), nullable=False),
    Column("try_karsiligi", _money()),
    Column("aciklama", String(500)),
    Column("karsit_hesap_no", String(26)),
    Column("kanal_kodu", String(20)),
    Column("rec_update_dt", DateTime),
    schema=CBS_RAW,
)

krediler = Table(
    "krediler", metadata,
    Column("kredi_id", Integer, primary_key=True, autoincrement=False),
    Column("musteri_id", Integer, nullable=False),
    Column("kredi_turu", String(30), nullable=False),
    Column("ana_para", _money(), nullable=False),
    Column("kalan_anapara", _money()),
    Column("faiz_orani", Numeric(6, 4)),
    Column("faiz_turu", String(10)),
    Column("vade_tarihi", Date, nullable=False),
    Column("kullandirma_tarihi", Date, nullable=False),
    Column("son_odeme_tarihi", Date),
    Column("gecikme_gunu", Integer),
    Column("bddk_grubu", String(2)),
    Column("karsilik_orani", Numeric(6, 2)),
    Column("teminat_degeri", _money()),
    Column("para_birimi", String(3)),
    Column("sube_id", Integer),
    Column("status_kodu", String(30)),
    Column("rec_update_dt", DateTime),
    schema=CBS_RAW,
)

kredi_odemeleri = Table(
    "kredi_odemeleri", metadata,
    Column("odeme_id", Integer, primary_key=True, autoincrement=False),
    Column("kredi_id", Integer, nullable=False),
    Column("vade_no", Integer, nullable=False),
    Column("planlanan_odeme_tarihi", Date, nullable=False),
    Column("gerceklesen_odeme_tarihi", Date),
    Column("planlanan_tutar", _money(), nullable=False),
    Column("odenen_tutar", _money()),
    Column("anapara_tutari", _money()),
    Column("faiz_tutari", _money()),
    Column("gecikme_faizi", _money()),
    Column("odeme_durumu", String(20)),
    Column("rec_update_dt", DateTime),
    schema=CBS_RAW,
)

kredi_kartlari = Table(
    "kredi_kartlari", metadata,
    Column("kart_id", Integer, primary_key=True, autoincrement=False),
    Column("musteri_id", Integer, nullable=False),
    Column("kart_no_masked", String(20)),
    Column("kart_turu", String(20)),
    Column("kredi_limiti", _money(12), nullable=False),
    Column("mevcut_limit", _money(12)),
    Column("son_ekstre_tutari", _money(12)),
    Column("asgari_odeme_tutari", _money(12)),
    Column("son_odeme_tarihi", Date),
    Column("son_kullanma_tarihi", Date),
    Column("status_kodu", String(20)),
    Column("rec_update_dt", DateTime),
    schema=CMS_RAW,
)

kart_islemleri = Table(
    "kart_islemleri", metadata,
    Column("islem_id", Integer, primary_key=True, autoincrement=False),
    Column("kart_id", Integer, nullable=False),
    Column("islem_tarihi", Date, nullable=False),
    Column("islem_turu", String(30), nullable=False),
    Column("tutar", _money(12), nullable=False),
    Column("para_birimi", String(3)),
    Column("try_karsiligi", _money(12)),
    Column("taksit_sayisi", Integer),
    Column("uye_isyeri_adi", String(100)),
    Column("uye_isyeri_mcc", String(4)),
    Column("islem_durumu", String(20)),
    Column("rec_update_dt", DateTime),
    schema=CMS_RAW,
)

kredi_skorlari = Table(
    "kredi_skorlari", metadata,
    Column("skor_id", Integer, primary_key=True, autoincrement=False),
    Column("musteri_id", Integer, nullable=False),
    Column("hesaplama_tarihi", Date, nullable=False),
    Column("kkb_skoru", Integer),
    Column("ic_skor", Numeric(5, 2)),
    Column("pd_orani", Numeric(8, 6)),
    Column("lgd_orani", Numeric(8, 6)),
    Column("ead_tutari", _money()),
    Column("risk_sinifi", String(5)),
    Column("rec_update_dt", DateTime),
    schema=RISK_RAW,
)

# Insertion order respects referential dependencies (parents first).
TABLES_IN_LOAD_ORDER = (
    subeler, musteriler, hesaplar, islemler, krediler, kredi_odemeleri,
    kredi_kartlari, kart_islemleri, kredi_skorlari,
)
