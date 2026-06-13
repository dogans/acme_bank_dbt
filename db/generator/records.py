"""Pure, deterministic generators for the Acme Bank synthetic source data.

Every function takes an explicit ``random.Random`` instance and returns a list
of plain dicts keyed by column name. No I/O, no globals — so each generator is
trivially unit-testable and reproducible for a given seed.
"""
from __future__ import annotations

import random
from datetime import date, datetime, timedelta

from db.generator import reference as ref

# Anchor "today" once per process so a dataset is internally consistent.
_TODAY = date.today()
_NOW = datetime.now()


# ── Small RNG helpers ────────────────────────────────────────────────────────
def _rand_date(rng: random.Random, start: date, end: date) -> date:
    span = (end - start).days
    return start + timedelta(days=rng.randint(0, max(span, 0)))


def _rand_amount(rng: random.Random, lo: float, hi: float, decimals: int = 2) -> float:
    return round(rng.uniform(lo, hi), decimals)


def _rand_tckn(rng: random.Random) -> str:
    digits = [rng.randint(1, 9)] + [rng.randint(0, 9) for _ in range(9)]
    digits.append(sum(digits) % 10)
    return "".join(map(str, digits))


def _rand_iban(rng: random.Random) -> str:
    return "TR" + "".join(str(rng.randint(0, 9)) for _ in range(24))


def _rand_tax_no(rng: random.Random) -> str:
    return "".join(str(rng.randint(0, 9)) for _ in range(10))


def _company_name(rng: random.Random) -> str:
    return f"{rng.choice(ref.COMPANY_WORDS)} {rng.choice(ref.COMPANY_WORDS)} {rng.choice(ref.COMPANY_SUFFIXES)}"


# ── Generators (one per source table) ────────────────────────────────────────
def generate_branches(rng: random.Random, n: int = 50) -> list[dict]:
    rows = []
    for sube_id in range(1, n + 1):
        _, prov_name, region = rng.choice(ref.PROVINCES)
        prov_code = next(p[0] for p in ref.PROVINCES if p[1] == prov_name)
        district = rng.choice(ref.DISTRICTS)
        rows.append({
            "sube_id": sube_id,
            "sube_kodu": f"S{sube_id:04d}",
            "sube_adi": f"{prov_name} {district} Şubesi",
            "bolge_kodu": region,
            "il_kodu": prov_code,
            "ilce": district,
            "adres": f"{district} Mah. {rng.randint(1, 200)}. Sok. No:{rng.randint(1, 50)}, {prov_name}",
            "acilis_tarihi": _rand_date(rng, date(2000, 1, 1), date(2018, 12, 31)),
            "status_kodu": "AKTIF",
            "rec_update_dt": _NOW,
        })
    return rows


def generate_customers(rng: random.Random, branches: list[dict], n: int) -> list[dict]:
    types = ["BIREYSEL"] * 78 + ["KOBI"] * 13 + ["KURUMSAL"] * 7 + ["OZEL"] * 2
    branch_ids = [b["sube_id"] for b in branches]
    ten_years_ago = _TODAY - timedelta(days=3650)
    rows = []
    for cust_id in range(1, n + 1):
        mtype = rng.choice(types)
        is_individual = mtype in ("BIREYSEL", "OZEL")
        if is_individual:
            first = rng.choice(ref.MALE_NAMES + ref.FEMALE_NAMES)
            last = rng.choice(ref.LAST_NAMES)
            dob = _rand_date(rng, date(1955, 1, 1), date(2000, 12, 31))
            tckn, tax_no = _rand_tckn(rng), None
        else:
            first, last, dob = _company_name(rng), None, None
            tckn, tax_no = None, _rand_tax_no(rng)
        rows.append({
            "musteri_id": cust_id,
            "musteri_tipi": mtype,
            "tc_kimlik_no": tckn,
            "vergi_no": tax_no,
            "adi": first,
            "soyadi": last,
            "dogum_tarihi": dob,
            "kayit_tarihi": _rand_date(rng, ten_years_ago, _TODAY - timedelta(days=30)),
            "status_kodu": rng.choices(["AKTIF", "PASIF", "KAPALI"], weights=[90, 7, 3])[0],
            "sube_id": rng.choice(branch_ids),
            "rec_create_dt": _NOW,
            "rec_update_dt": _NOW,
        })
    return rows


def generate_accounts(rng: random.Random, customers: list[dict]) -> list[dict]:
    rows = []
    hesap_id = 1
    for cust in customers:
        corporate = cust["musteri_tipi"] in ("KURUMSAL", "KOBI")
        n_accts = (rng.choices([1, 2, 3, 4], weights=[30, 45, 20, 5])[0] if corporate
                   else rng.choices([1, 2, 3], weights=[40, 45, 15])[0])
        extra = rng.sample(["VADELI", "TASARRUF", "DOVIZ", "ALTIN", "YATIRIM"],
                           k=min(n_accts - 1, 5))
        for atype in ["VADESIZ"] + extra:
            if atype == "ALTIN":
                ccy = "XAU"
            elif atype in ("VADESIZ", "VADELI", "TASARRUF"):
                ccy = "TRY"
            else:
                ccy = rng.choice(["USD", "EUR", "TRY"])
            balance = _rand_amount(rng, 100, 500_000 if corporate else 100_000)
            blocked = _rand_amount(rng, 0, balance * 0.05) if rng.random() < 0.1 else 0
            open_d = _rand_date(rng, max(cust["kayit_tarihi"], _TODAY - timedelta(days=3650)),
                                _TODAY - timedelta(days=30))
            status = rng.choices(["AKTIF", "PASIF", "KAPALI"], weights=[92, 5, 3])[0]
            close_d = _rand_date(rng, open_d + timedelta(days=30), _TODAY) if status == "KAPALI" else None
            rows.append({
                "hesap_id": hesap_id,
                "musteri_id": cust["musteri_id"],
                "hesap_no": _rand_iban(rng),
                "hesap_turu": atype,
                "para_birimi": ccy,
                "bakiye": balance,
                "bloke_tutar": blocked,
                "hesap_acilis_tarihi": open_d,
                "hesap_kapanma_tarihi": close_d,
                "status_kodu": status,
                "sube_id": cust["sube_id"],
                "rec_update_dt": _NOW,
            })
            hesap_id += 1
    return rows


def generate_transactions(rng: random.Random, accounts: list[dict]) -> list[dict]:
    two_years_ago = _TODAY - timedelta(days=730)
    rows = []
    islem_id = 1
    for acct in accounts:
        if acct["status_kodu"] != "AKTIF":
            continue
        ccy = acct["para_birimi"]
        n_txn = rng.choices([2, 5, 10, 20, 40], weights=[10, 25, 35, 20, 10])[0]
        for _ in range(n_txn):
            itype = rng.choice(ref.TXN_TYPES)
            tarih = _rand_date(rng, two_years_ago, _TODAY)
            amount = _rand_amount(rng, 10, 25_000) * rng.choice([-1, 1])
            try_eq = round(abs(amount) * ref.FX_TO_TRY.get(ccy, 1.0), 2)
            transfer = itype in ("EFT", "HAVALE", "FAST")
            rows.append({
                "islem_id": islem_id,
                "hesap_id": acct["hesap_id"],
                "islem_turu": itype,
                "islem_tarihi": tarih,
                "valor_tarihi": tarih,
                "tutar": round(amount, 2),
                "para_birimi": ccy,
                "try_karsiligi": try_eq,
                "aciklama": f"{itype} işlemi",
                "karsit_hesap_no": _rand_iban(rng) if transfer else None,
                "kanal_kodu": ref.CHANNEL_BY_TXN_TYPE.get(itype, "INTERNET"),
                "rec_update_dt": _NOW,
            })
            islem_id += 1
    return rows


def _months_between(start: date, end: date) -> int:
    return max(1, round((end - start).days / 30))


def generate_loans(rng: random.Random, customers: list[dict], borrower_ratio: float = 0.38) -> list[dict]:
    five_years_ago = _TODAY - timedelta(days=1825)
    retail_types = ["IHTIYAC", "KONUT", "TASIT", "ISLETME", "SPOT", "ROTATIF", "TARIM"]
    bddk_dist = ["1"] * 6 + ["2", "2", "3", "4", "5"]
    n_borrowers = max(1, int(len(customers) * borrower_ratio))
    borrowers = rng.sample(customers, k=min(n_borrowers, len(customers)))
    rows = []
    for kredi_id, cust in enumerate(borrowers, start=1):
        corporate = cust["musteri_tipi"] in ("KURUMSAL", "KOBI")
        ltype = rng.choice(["ISLETME", "SPOT", "ROTATIF"] if corporate else retail_types)
        principal = _rand_amount(rng, 5_000, 2_000_000 if corporate else 500_000)
        term_mo = rng.choice([6, 12, 18, 24, 36, 48, 60, 84, 120])
        disb_d = _rand_date(rng, five_years_ago, _TODAY - timedelta(days=60))
        mat_d = disb_d + timedelta(days=term_mo * 30)
        bddk_g = rng.choice(bddk_dist)
        dpd = {
            "1": 0,
            "2": rng.randint(30, 89),
            "3": rng.randint(90, 179),
            "4": rng.randint(180, 359),
            "5": rng.randint(360, 720),
        }[bddk_g]
        outstanding = 0 if mat_d < _TODAY else round(principal * rng.uniform(0.1, 0.95), 2)
        collateral = round(principal * rng.uniform(0, 1.5), 2) if ltype in ("KONUT", "ISLETME") else 0
        status = ("AKTIF" if mat_d > _TODAY and bddk_g in ("1", "2")
                  else "TAKIP" if bddk_g in ("3", "4", "5") else "KAPALI")
        rows.append({
            "kredi_id": kredi_id,
            "musteri_id": cust["musteri_id"],
            "kredi_turu": ltype,
            "ana_para": round(principal, 2),
            "kalan_anapara": outstanding,
            "faiz_orani": _rand_amount(rng, 28.0, 55.0, 4),
            "faiz_turu": rng.choice(["SABIT", "DEGISKEN"]),
            "vade_tarihi": mat_d,
            "kullandirma_tarihi": disb_d,
            "son_odeme_tarihi": _rand_date(rng, disb_d, _TODAY) if dpd == 0 else None,
            "gecikme_gunu": dpd,
            "bddk_grubu": bddk_g,
            "karsilik_orani": ref.PROVISION_RATE_BY_GROUP[bddk_g],
            "teminat_degeri": collateral,
            "para_birimi": "TRY",
            "sube_id": cust["sube_id"],
            "status_kodu": status,
            "rec_update_dt": _NOW,
        })
    return rows


def generate_loan_payments(rng: random.Random, loans: list[dict]) -> list[dict]:
    rows = []
    odeme_id = 1
    for loan in loans:
        principal = float(loan["ana_para"])
        rate_mo = float(loan["faiz_orani"]) / 100 / 12
        disb_d, mat_d, dpd = loan["kullandirma_tarihi"], loan["vade_tarihi"], loan["gecikme_gunu"]
        n_mo = _months_between(disb_d, mat_d)
        monthly = round(principal * rate_mo / (1 - (1 + rate_mo) ** -n_mo), 2) if rate_mo > 0 else round(principal / n_mo, 2)

        balance = principal
        pay_d = disb_d + timedelta(days=30)
        for vade_no in range(1, n_mo + 1):
            if pay_d > min(mat_d, _TODAY):
                break
            interest_p = round(balance * rate_mo, 2)
            principal_p = round(monthly - interest_p, 2)
            balance = max(0.0, balance - principal_p)
            overdue = dpd > 0 and (_TODAY - pay_d).days <= dpd
            if overdue:
                status, actual_d, paid = "GECIKTI", None, 0
                late_int = round(monthly * 0.15 * (_TODAY - pay_d).days / 365, 2)
            else:
                days_late = rng.choices([0, 1, 3, 7], weights=[80, 10, 6, 4])[0]
                status, actual_d, paid = "ODENDI", pay_d + timedelta(days=days_late), monthly
                late_int = round(monthly * 0.15 * days_late / 365, 2)
            rows.append({
                "odeme_id": odeme_id,
                "kredi_id": loan["kredi_id"],
                "vade_no": vade_no,
                "planlanan_odeme_tarihi": pay_d,
                "gerceklesen_odeme_tarihi": actual_d,
                "planlanan_tutar": monthly,
                "odenen_tutar": paid,
                "anapara_tutari": principal_p,
                "faiz_tutari": interest_p,
                "gecikme_faizi": late_int,
                "odeme_durumu": status,
                "rec_update_dt": _NOW,
            })
            odeme_id += 1
            pay_d += timedelta(days=30)
    return rows


def generate_credit_cards(rng: random.Random, customers: list[dict], coverage: float = 0.55) -> list[dict]:
    eligible = [c for c in customers if c["musteri_tipi"] in ("BIREYSEL", "OZEL")]
    n_cards = min(int(len(customers) * coverage), len(eligible))
    holders = rng.sample(eligible, k=n_cards) if n_cards else []
    rows = []
    for kart_id, cust in enumerate(holders, start=1):
        limit = _rand_amount(rng, 2_000, 100_000)
        used = _rand_amount(rng, 0, limit)
        statement = round(used * rng.uniform(0.1, 0.9), 2)
        rows.append({
            "kart_id": kart_id,
            "musteri_id": cust["musteri_id"],
            "kart_no_masked": f"**** **** **** {rng.randint(1000, 9999)}",
            "kart_turu": rng.choices(["KLASIK", "GOLD", "PLATINUM", "BUSINESS", "UNIVERSITE"],
                                     weights=[45, 25, 15, 12, 3])[0],
            "kredi_limiti": round(limit, 2),
            "mevcut_limit": round(limit - used, 2),
            "son_ekstre_tutari": statement,
            "asgari_odeme_tutari": round(statement * 0.05, 2),
            "son_odeme_tarihi": _TODAY + timedelta(days=rng.randint(5, 20)),
            "son_kullanma_tarihi": _rand_date(rng, _TODAY, _TODAY + timedelta(days=1825)),
            "status_kodu": rng.choices(["AKTIF", "BLOKELI", "IPTAL"], weights=[92, 5, 3])[0],
            "rec_update_dt": _NOW,
        })
    return rows


def generate_card_transactions(rng: random.Random, cards: list[dict]) -> list[dict]:
    two_years_ago = _TODAY - timedelta(days=730)
    rows = []
    islem_id = 1
    for card in cards:
        if card["status_kodu"] != "AKTIF":
            continue
        n_txn = rng.choices([3, 8, 15, 25, 40], weights=[10, 25, 35, 22, 8])[0]
        for _ in range(n_txn):
            itype = rng.choices(["ALISVERIS", "NAKIT_AVANS", "IADE", "TAKSIT_ODEME"],
                                weights=[75, 10, 8, 7])[0]
            amount = _rand_amount(rng, 15, 5_000)
            merchant, mcc = rng.choice(ref.MERCHANTS)
            rows.append({
                "islem_id": islem_id,
                "kart_id": card["kart_id"],
                "islem_tarihi": _rand_date(rng, two_years_ago, _TODAY),
                "islem_turu": itype,
                "tutar": amount,
                "para_birimi": "TRY",
                "try_karsiligi": amount,
                "taksit_sayisi": rng.choice([1, 1, 1, 3, 6, 9, 12]) if itype == "ALISVERIS" else 1,
                "uye_isyeri_adi": merchant,
                "uye_isyeri_mcc": mcc,
                "islem_durumu": rng.choices(["BASARILI", "IPTAL", "IADE"], weights=[90, 5, 5])[0],
                "rec_update_dt": _NOW,
            })
            islem_id += 1
    return rows


def generate_credit_scores(rng: random.Random, customers: list[dict], loans: list[dict]) -> list[dict]:
    ead_by_customer: dict[int, float] = {}
    for loan in loans:
        ead_by_customer[loan["musteri_id"]] = ead_by_customer.get(loan["musteri_id"], 0.0) + float(loan["kalan_anapara"])
    rows = []
    for skor_id, cust in enumerate(customers, start=1):
        rows.append({
            "skor_id": skor_id,
            "musteri_id": cust["musteri_id"],
            "hesaplama_tarihi": _rand_date(rng, _TODAY - timedelta(days=90), _TODAY),
            "kkb_skoru": rng.randint(300, 1900),
            "ic_skor": round(rng.uniform(10, 99), 2),
            "pd_orani": round(rng.uniform(0.001, 0.15), 6),
            "lgd_orani": round(rng.uniform(0.20, 0.80), 6),
            "ead_tutari": round(ead_by_customer.get(cust["musteri_id"], 0.0), 2),
            "risk_sinifi": rng.choices(ref.RISK_CLASSES, weights=ref.RISK_CLASS_WEIGHTS)[0],
            "rec_update_dt": _NOW,
        })
    return rows


def build_dataset(seed: int = 42, n_customers: int = 2_000) -> dict[str, list[dict]]:
    """Generate a complete, internally-consistent dataset keyed by table name."""
    rng = random.Random(seed)
    branches = generate_branches(rng)
    customers = generate_customers(rng, branches, n_customers)
    accounts = generate_accounts(rng, customers)
    loans = generate_loans(rng, customers)
    cards = generate_credit_cards(rng, customers)
    return {
        "subeler": branches,
        "musteriler": customers,
        "hesaplar": accounts,
        "islemler": generate_transactions(rng, accounts),
        "krediler": loans,
        "kredi_odemeleri": generate_loan_payments(rng, loans),
        "kredi_kartlari": cards,
        "kart_islemleri": generate_card_transactions(rng, cards),
        "kredi_skorlari": generate_credit_scores(rng, customers, loans),
    }
