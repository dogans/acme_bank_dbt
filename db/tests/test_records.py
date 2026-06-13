"""Pure-function tests for the data generator — no database required."""
from __future__ import annotations

import random

import pytest

from db.generator import reference as ref
from db.generator.records import (
    build_dataset,
    generate_accounts,
    generate_branches,
    generate_customers,
    generate_loans,
)


def test_build_dataset_is_deterministic():
    a = build_dataset(seed=7, n_customers=120)
    b = build_dataset(seed=7, n_customers=120)
    assert a == b


def test_seed_changes_output():
    a = build_dataset(seed=1, n_customers=120)
    b = build_dataset(seed=2, n_customers=120)
    assert a["musteriler"] != b["musteriler"]


def test_customer_count_matches_request():
    ds = build_dataset(seed=42, n_customers=250)
    assert len(ds["musteriler"]) == 250


def test_referential_integrity():
    ds = build_dataset(seed=42, n_customers=300)
    customer_ids = {c["musteri_id"] for c in ds["musteriler"]}
    account_ids = {a["hesap_id"] for a in ds["hesaplar"]}
    loan_ids = {loan["kredi_id"] for loan in ds["krediler"]}
    card_ids = {c["kart_id"] for c in ds["kredi_kartlari"]}

    assert {a["musteri_id"] for a in ds["hesaplar"]} <= customer_ids
    assert {t["hesap_id"] for t in ds["islemler"]} <= account_ids
    assert {p["kredi_id"] for p in ds["kredi_odemeleri"]} <= loan_ids
    assert {t["kart_id"] for t in ds["kart_islemleri"]} <= card_ids
    assert {s["musteri_id"] for s in ds["kredi_skorlari"]} <= customer_ids


def test_pii_tckn_only_for_individuals():
    ds = build_dataset(seed=42, n_customers=400)
    for cust in ds["musteriler"]:
        if cust["musteri_tipi"] in ("BIREYSEL", "OZEL"):
            assert cust["tc_kimlik_no"] is not None
            assert len(cust["tc_kimlik_no"]) == 11
            assert cust["tc_kimlik_no"].isdigit()
        else:  # corporate
            assert cust["tc_kimlik_no"] is None
            assert cust["vergi_no"] is not None


def test_provision_rate_matches_bddk_group():
    # Mirrors tests/assert_loan_provision_rate_matches_bddk_group.sql
    ds = build_dataset(seed=42, n_customers=500)
    for loan in ds["krediler"]:
        assert loan["karsilik_orani"] == ref.PROVISION_RATE_BY_GROUP[loan["bddk_grubu"]]


def test_npl_loans_have_positive_dpd():
    ds = build_dataset(seed=42, n_customers=500)
    for loan in ds["krediler"]:
        if loan["bddk_grubu"] in ("3", "4", "5"):
            assert loan["gecikme_gunu"] >= 90


def test_accounts_have_one_demand_deposit_each_customer():
    rng = random.Random(42)
    branches = generate_branches(rng)
    customers = generate_customers(rng, branches, 100)
    accounts = generate_accounts(rng, customers)
    by_customer: dict[int, list[str]] = {}
    for acct in accounts:
        by_customer.setdefault(acct["musteri_id"], []).append(acct["hesap_turu"])
    for types in by_customer.values():
        assert "VADESIZ" in types


def test_loan_payments_generated_for_loans():
    ds = build_dataset(seed=42, n_customers=400)
    if ds["krediler"]:
        assert len(ds["kredi_odemeleri"]) > 0


def test_credit_score_ead_aggregates_loan_balances():
    rng = random.Random(3)
    branches = generate_branches(rng)
    customers = generate_customers(rng, branches, 200)
    loans = generate_loans(rng, customers)
    expected = {}
    for loan in loans:
        expected[loan["musteri_id"]] = expected.get(loan["musteri_id"], 0.0) + float(loan["kalan_anapara"])
    from db.generator.records import generate_credit_scores
    scores = generate_credit_scores(rng, customers, loans)
    for score in scores:
        assert score["ead_tutari"] == pytest.approx(round(expected.get(score["musteri_id"], 0.0), 2))


@pytest.mark.performance
def test_large_volume_generation():
    ds = build_dataset(seed=42, n_customers=10_000)
    assert len(ds["musteriler"]) == 10_000
    assert len(ds["islemler"]) > 100_000
