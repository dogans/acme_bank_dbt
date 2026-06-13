"""Static reference data and domain distributions for the data generator.

Pure data, no logic — kept apart so the generator functions read cleanly.
"""
from __future__ import annotations

# ── Names ────────────────────────────────────────────────────────────────────
MALE_NAMES = [
    "Ahmet", "Mehmet", "Mustafa", "Ali", "Hüseyin", "Hasan", "İbrahim", "Emre",
    "Burak", "Murat", "Kemal", "Selim", "Fatih", "Recep", "Ömer", "Yusuf",
    "Osman", "Tarık", "Sinan", "Serhat", "Volkan", "Cem", "Berk", "Onur",
]
FEMALE_NAMES = [
    "Fatma", "Ayşe", "Zeynep", "Emine", "Hatice", "Esra", "Selin", "Gül",
    "Pınar", "Nurcan", "Özge", "Ceren", "Elif", "Merve", "Büşra", "Melis",
    "Dilan", "Sevgi", "Sibel", "Derya", "Neslihan", "Cansu", "İrem", "Gamze",
]
LAST_NAMES = [
    "Yılmaz", "Kaya", "Demir", "Çelik", "Şahin", "Yıldız", "Yıldırım", "Öztürk",
    "Aydın", "Arslan", "Doğan", "Kılıç", "Aslan", "Çetin", "Koç", "Kurt",
    "Özdemir", "Bulut", "Şimşek", "Erdoğan", "Güneş", "Çakır", "Bozkurt", "Polat",
]
COMPANY_SUFFIXES = [
    "A.Ş.", "Ltd. Şti.", "Holding A.Ş.", "Ticaret A.Ş.", "Sanayi A.Ş.",
    "Grup A.Ş.", "İnşaat A.Ş.", "Tekstil A.Ş.",
]
COMPANY_WORDS = [
    "Anadolu", "Türk", "İstanbul", "Marmara", "Yıldız", "Güneş", "Boğaz",
    "Akdeniz", "Karadeniz", "Ege", "Doğu", "Batı", "Kuzey", "Güney", "Atlas",
]

# ── Geography: (province_code, province_name, region_code) ───────────────────
PROVINCES = [
    (34, "İstanbul", "MARMARA"), (6, "Ankara", "IC_ANADOLU"),
    (35, "İzmir", "EGE"), (16, "Bursa", "MARMARA"),
    (1, "Adana", "AKDENIZ"), (7, "Antalya", "AKDENIZ"),
    (38, "Kayseri", "IC_ANADOLU"), (27, "Gaziantep", "GUNEYDOGU_ANADOLU"),
    (55, "Samsun", "KARADENIZ"), (25, "Erzurum", "DOGU_ANADOLU"),
    (61, "Trabzon", "KARADENIZ"), (42, "Konya", "IC_ANADOLU"),
    (33, "Mersin", "AKDENIZ"), (31, "Hatay", "AKDENIZ"),
    (45, "Manisa", "EGE"), (10, "Balıkesir", "MARMARA"),
    (21, "Diyarbakır", "GUNEYDOGU_ANADOLU"), (48, "Muğla", "EGE"),
    (26, "Eskişehir", "IC_ANADOLU"), (41, "Kocaeli", "MARMARA"),
]
DISTRICTS = [
    "Merkez", "Kadıköy", "Beşiktaş", "Şişli", "Üsküdar", "Karşıyaka", "Bornova",
    "Nilüfer", "Osmangazi", "Çankaya", "Keçiören", "Mamak", "Muratpaşa", "Kepez",
    "Melikgazi", "Talas", "Bağcılar", "Pendik", "Maltepe", "Ümraniye",
]

# ── Merchants: (name, mcc) ───────────────────────────────────────────────────
MERCHANTS = [
    ("Migros", "5411"), ("CarrefourSA", "5411"), ("A101", "5411"), ("BIM", "5411"),
    ("MediaMarkt", "5734"), ("Teknosa", "5722"), ("Turkcell", "4813"),
    ("Shell", "5172"), ("OPet", "5172"), ("Starbucks", "5812"),
    ("McDonald's", "5812"), ("Zara", "5621"), ("LC Waikiki", "5621"),
    ("Domino's", "5812"), ("Getir", "7372"), ("Trendyol", "5945"),
    ("Hepsiburada", "5945"), ("Boyner", "5600"),
]

# ── Transaction channels ─────────────────────────────────────────────────────
TXN_TYPES = ["EFT", "HAVALE", "FAST", "ATM", "POS", "INTERNET", "MOBIL",
             "SWIFT", "FAIZ", "KOMISYON"]
CHANNEL_BY_TXN_TYPE = {
    "EFT": "INTERNET", "HAVALE": "SUBE", "FAST": "MOBIL", "ATM": "ATM",
    "POS": "ATM", "INTERNET": "INTERNET", "MOBIL": "MOBIL",
    "SWIFT": "SUBE", "FAIZ": "INTERNAL", "KOMISYON": "INTERNAL",
}

# ── FX rates (must mirror seeds/currency_codes.csv) ──────────────────────────
FX_TO_TRY = {"TRY": 1.0, "USD": 32.5, "EUR": 35.2, "GBP": 41.1, "XAU": 2400.0}

# ── BDDK provision rates by group (mirrors loan_classification_thresholds) ───
PROVISION_RATE_BY_GROUP = {"1": 0, "2": 0, "3": 20, "4": 50, "5": 100}

RISK_CLASSES = ["AAA", "AA", "A", "BBB", "BB", "B", "CCC", "D"]
RISK_CLASS_WEIGHTS = [5, 10, 20, 25, 18, 12, 7, 3]
