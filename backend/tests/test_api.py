"""Tests de l'API RX Care (MongoDB doit tourner en local).

Lancer : python -m pytest
"""
import os
from datetime import timedelta
from pathlib import Path

os.environ["MONGO_DB"] = "rxcare_test"

import pytest
from fastapi.testclient import TestClient

from app import horloge, ocr
from app.db import charger_donnees_demo, connecter
from app.main import app

ORDONNANCES = Path(__file__).resolve().parents[2] / "docs" / "ordonnances_demo"


@pytest.fixture()
def client():
    horloge.reinitialiser()
    # Les tests se déroulent un mardi à 10 h (heure de Tunis), quand les officines sont ouvertes
    t = horloge.maintenant_tunis()
    cible = t.replace(hour=10, minute=0, second=0, microsecond=0) + timedelta(days=(1 - t.weekday()) % 7 or 7)
    horloge.avancer((cible - t).total_seconds() / 60)
    charger_donnees_demo(connecter(), reinitialiser=True)
    with TestClient(app) as c:
        yield c
    horloge.reinitialiser()


def connexion_patient(client, telephone="22123456"):
    code = client.post("/api/auth/code", json={"telephone": telephone}).json()["code_demo"]
    jeton = client.post("/api/auth/patient", json={"telephone": telephone, "code": code}).json()["jeton"]
    return {"Authorization": f"Bearer {jeton}"}


def connexion_pharmacien(client, telephone):
    code = client.post("/api/auth/code", json={"telephone": telephone, "role": "pharmacien"}).json()["code_demo"]
    r = client.post("/api/auth/pharmacien", json={"telephone": telephone, "code": code})
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['jeton']}"}


def telephone_officine(client, pharmacie_id):
    db = connecter()
    return db.pharmaciens.find_one({"pharmacie_id": pharmacie_id})["telephone"]


def premiere_en_stock(client, medicament="metformine-850", delegation="ariana-ville", niveau=1):
    r = client.get("/api/recherche", params={"medicament_id": medicament, "delegation": delegation, "niveau": niveau}).json()
    ok = [p for p in r["pharmacies"] if p["niveau_stock"] in ("disponible", "peu") and p["ouverte"]
          and connecter().pharmaciens.find_one({"pharmacie_id": p["id"]})]
    return ok[0]


def test_api_en_ligne(client):
    r = client.get("/").json()
    assert r["statut"] == "en ligne"
    assert r["medicaments"] == 30
    assert r["pharmacies"] > 50


def test_recherche_marque_et_dci(client):
    assert any(m["id"] == "metformine-850" for m in client.get("/api/medicaments", params={"q": "glucophage 850"}).json())
    assert [m["id"] for m in client.get("/api/medicaments", params={"q": "levothyrox"}).json()] == [
        "levothyroxine-100", "levothyroxine-50"
    ]


def test_niveaux_de_stock_et_elargissement(client):
    r = client.get("/api/recherche", params={"medicament_id": "metformine-850", "delegation": "raoued"}).json()
    assert r["zone"] == "Raoued" and r["zone_suivante"] == "Gouvernorat de l'Ariana"
    assert {p["niveau_stock"] for p in r["pharmacies"]} <= {"disponible", "peu", "rupture"}
    assert all(p["stock_maj_le"] for p in r["pharmacies"])
    # Aucune quantité exacte n'est exposée
    assert "quantite" not in r["pharmacies"][0]
    plus_large = client.get("/api/recherche", params={"medicament_id": "metformine-850", "delegation": "raoued", "niveau": 2}).json()
    assert len(plus_large["pharmacies"]) > len(r["pharmacies"])


def test_garde(client):
    r = client.get("/api/garde", params={"delegation": "ariana-ville"}).json()
    assert r["pharmacies"] and all(p["de_garde"] for p in r["pharmacies"])


def test_connexion_code_sms(client):
    assert client.post("/api/auth/code", json={"telephone": "123"}).status_code == 422
    client.post("/api/auth/code", json={"telephone": "+216 22 123 456"})
    assert client.post("/api/auth/patient", json={"telephone": "22123456", "code": "000000"}).status_code == 400
    assert client.get("/api/reservations").status_code == 401
    h = connexion_patient(client)
    assert client.get("/api/moi", headers=h).json()["telephone"].startswith("22")


def test_cycle_complet_reservation(client):
    h = connexion_patient(client)
    p = premiere_en_stock(client)
    r = client.post("/api/reservations", headers=h, json={
        "pharmacie_id": p["id"], "medicament_id": "metformine-850", "quantite": 1, "profil_id": "moi"})
    assert r.status_code == 201, r.text
    res = r.json()
    assert res["statut"] == "en_attente" and res["qr"].startswith("RXCARE:")

    hp = connexion_pharmacien(client, telephone_officine(client, p["id"]))
    boite = client.get("/api/pharmacien/reservations", headers=hp).json()
    assert [x["id"] for x in boite["a_confirmer"]] == [res["id"]]
    assert "code" not in boite["a_confirmer"][0]  # le pharmacien ne voit pas le code avant le scan

    assert client.post(f"/api/pharmacien/reservations/{res['id']}/confirmer", headers=hp).json()["statut"] == "confirmee"
    detail = client.get(f"/api/reservations/{res['id']}", headers=h).json()
    assert detail["statut"] == "confirmee" and detail["limite_retrait"]
    notifs = client.get("/api/notifications", headers=h).json()
    assert notifs["non_lues"] == 1 and notifs["notifications"][0]["type"] == "reservation_confirmee"

    lu = client.post("/api/pharmacien/qr", headers=hp, json={"contenu": res["qr"]})
    assert lu.status_code == 200 and lu.json()["id"] == res["id"]
    assert client.post(f"/api/pharmacien/reservations/{res['id']}/remettre", headers=hp).json()["statut"] == "cloturee"
    assert client.post("/api/pharmacien/qr", headers=hp, json={"contenu": res["qr"]}).status_code == 409


def test_regles_anti_accaparement(client):
    h = connexion_patient(client)
    p = premiere_en_stock(client)
    corps = {"pharmacie_id": p["id"], "medicament_id": "metformine-850", "profil_id": "moi"}
    # Sans ordonnance : 1 boîte au plus
    assert client.post("/api/reservations", headers=h, json={**corps, "quantite": 2}).status_code == 422
    # Avec ordonnance : plafond = quantité prescrite
    o = client.post("/api/ordonnances", json={"lignes": [{"medicament_id": "metformine-850", "quantite": 2}]}).json()
    assert client.post("/api/reservations", headers=h, json={**corps, "quantite": 3, "ordonnance_id": o["id"]}).status_code == 422
    ok = client.post("/api/reservations", headers=h, json={**corps, "quantite": 1, "ordonnance_id": o["id"]})
    assert ok.status_code == 201
    # Une seule réservation active par médicament et par profil
    assert client.post("/api/reservations", headers=h, json={**corps, "quantite": 1, "ordonnance_id": o["id"]}).status_code == 409
    # … mais un proche peut avoir la sienne
    papa = client.post("/api/reservations", headers=h, json={**corps, "profil_id": "papa", "quantite": 1, "ordonnance_id": o["id"]})
    assert papa.status_code == 201
    # Ordonnance épuisée (2 boîtes déjà réservées)
    client.post(f"/api/reservations/{ok.json()['id']}/annuler", headers=h)
    autre = client.post("/api/reservations", headers=h, json={**corps, "profil_id": "enfant", "quantite": 2, "ordonnance_id": o["id"]})
    assert autre.status_code == 422


def test_expiration_15_min_puis_alternatives(client):
    h = connexion_patient(client)
    p = premiere_en_stock(client)
    res = client.post("/api/reservations", headers=h, json={
        "pharmacie_id": p["id"], "medicament_id": "metformine-850", "quantite": 1, "profil_id": "moi",
        "delegation": "ariana-ville", "niveau": 1}).json()
    horloge.avancer(16)
    detail = client.get(f"/api/reservations/{res['id']}", headers=h).json()
    assert detail["statut"] == "expiree" and "15 min" in detail["motif"]
    alt = client.get(f"/api/reservations/{res['id']}/alternatives", headers=h).json()
    assert alt and all(a["id"] != p["id"] for a in alt)


def test_expiration_2_h_et_refus(client):
    h = connexion_patient(client)
    p = premiere_en_stock(client)
    hp = connexion_pharmacien(client, telephone_officine(client, p["id"]))
    res = client.post("/api/reservations", headers=h, json={
        "pharmacie_id": p["id"], "medicament_id": "metformine-850", "quantite": 1, "profil_id": "moi"}).json()
    client.post(f"/api/pharmacien/reservations/{res['id']}/confirmer", headers=hp)
    horloge.avancer(121)
    assert client.get(f"/api/reservations/{res['id']}", headers=h).json()["statut"] == "expiree"

    res2 = client.post("/api/reservations", headers=h, json={
        "pharmacie_id": p["id"], "medicament_id": "metformine-850", "quantite": 1, "profil_id": "moi"}).json()
    r = client.post(f"/api/pharmacien/reservations/{res2['id']}/refuser", headers=hp, json={"motif": "plus_en_rayon"}).json()
    assert r["statut"] == "refusee" and r["motif"] == "Plus en rayon"


def test_stock_affiche_moins_reservations(client):
    db = connecter()
    p = premiere_en_stock(client)
    db.stocks.update_one({"pharmacie_id": p["id"], "medicament_id": "metformine-850"}, {"$set": {"quantite": 1}})
    h = connexion_patient(client)
    client.post("/api/reservations", headers=h, json={
        "pharmacie_id": p["id"], "medicament_id": "metformine-850", "quantite": 1, "profil_id": "moi"})
    r = client.get("/api/recherche", params={"medicament_id": "metformine-850", "delegation": p["delegation"]}).json()
    assert next(x for x in r["pharmacies"] if x["id"] == p["id"])["niveau_stock"] == "rupture"
    h2 = connexion_patient(client, "55111222")
    autre = client.post("/api/reservations", headers=h2, json={
        "pharmacie_id": p["id"], "medicament_id": "metformine-850", "quantite": 1, "profil_id": "moi"})
    assert autre.status_code == 409


def test_alerte_retour_en_stock(client):
    db = connecter()
    h = connexion_patient(client)
    # Rupture partout à Raoued pour ce test
    db.stocks.update_many({"medicament_id": "insuline-glargine-100", "delegation": "raoued"}, {"$set": {"quantite": 0}})
    db.simu_mouvements.insert_many([
        {"pharmacie_id": p["_id"], "medicament_id": "insuline-glargine-100", "quantite": -100, "type": "vente"}
        for p in db.pharmacies.find({"delegation": "raoued"})
    ])
    a = client.post("/api/alertes", headers=h, json={
        "medicament_id": "insuline-glargine-100", "delegation": "raoued", "niveau": 1, "profil_id": "papa", "profil_nom": "Papa"})
    assert a.status_code == 201
    assert len(client.get("/api/alertes", headers=h).json()) == 1
    livraison = client.post("/api/demo/livraison", json={"pharmacie_id": "ph-raoued-1", "medicament_id": "insuline-glargine-100", "quantite": 105})
    assert livraison.status_code == 201
    notifs = client.get("/api/notifications", headers=h).json()["notifications"]
    assert notifs[0]["type"] == "retour_en_stock"
    assert client.get("/api/alertes", headers=h).json() == []


def test_inscription_pharmacien_et_logiciel(client):
    libres = client.get("/api/demo/inscription").json()
    numero = libres[0]["numero_ordre"]
    assert client.post("/api/pharmaciens/verifier-ordre", json={"numero_ordre": "99999"}).status_code == 404
    info = client.post("/api/pharmaciens/verifier-ordre", json={"numero_ordre": numero}).json()
    assert info["pharmacie"]["id"] == libres[0]["pharmacie_id"]
    code = client.post("/api/auth/code", json={"telephone": "29000111", "role": "inscription"}).json()["code_demo"]
    r = client.post("/api/pharmaciens/inscription", json={"numero_ordre": numero, "telephone": "29000111", "code": code})
    assert r.status_code == 201 and r.json()["logiciel"] is None
    hp = {"Authorization": f"Bearer {r.json()['jeton']}"}
    assert client.post("/api/pharmacien/logiciel", headers=hp, json={"nom": "Officine Pro", "cle": "ADMIN-123"}).status_code == 422
    ok = client.post("/api/pharmacien/logiciel", headers=hp, json={"nom": "Officine Pro", "cle": "RO-7F3K9"}).json()
    assert ok["medicaments_lus"] == 30 and ok["logiciel"]["lecture_seule"]
    assert client.post("/api/pharmaciens/verifier-ordre", json={"numero_ordre": numero}).status_code == 409


def test_pause(client):
    h = connexion_patient(client)
    p = premiere_en_stock(client)
    hp = connexion_pharmacien(client, telephone_officine(client, p["id"]))
    assert client.put("/api/pharmacien/pause", headers=hp, json={"en_pause": True}).json()["pharmacie"]["en_pause"]
    r = client.post("/api/reservations", headers=h, json={
        "pharmacie_id": p["id"], "medicament_id": "metformine-850", "quantite": 1, "profil_id": "moi"})
    assert r.status_code == 409 and "pause" in r.json()["detail"]


@pytest.mark.skipif(not ocr.ocr_disponible(), reason="RapidOCR non installé")
def test_lecture_ordonnance(client):
    with open(ORDONNANCES / "ordonnance_demo_1.png", "rb") as f:
        r = client.post("/api/ordonnances/lecture", files={"image": ("o.png", f, "image/png")})
    assert r.status_code == 200, r.text
    trouves = {m["medicament"]["id"]: m["quantite"] for m in r.json()["medicaments"]}
    assert trouves == {"metformine-850": 2, "levothyroxine-50": 3, "insuline-glargine-100": 1, "paracetamol-1000": 1}
