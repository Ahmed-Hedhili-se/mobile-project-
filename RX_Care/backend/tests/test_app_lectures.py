"""Lectures ajoutées pour l'application mobile."""
from conftest import connecter_patient, connecter_pharmacien
from rxcare.taches import synchroniser_stocks


def test_zones_des_officines_actives(client):
    assert client.get("/zones").json() == [{"gouvernorat": "Ariana", "delegation": "Raoued", "officines": 2}]


def test_reservation_avec_noms_et_notifications_cloisonnees(client):
    patient = connecter_patient(client)
    ph = connecter_pharmacien(client)
    r = client.post("/reservations", headers=patient,
                    json={"officineId": "off-ben-salah", "lignes": [{"medicamentId": "med-glucophage-850", "quantite": 1}]})
    assert r.status_code == 201, r.text
    assert r.json()["officine"]["nom"] == "Pharmacie Ben Salah"
    assert r.json()["lignes"][0]["medicament"] == "Glucophage 850 mg"
    assert client.get("/officine", headers=ph).json()["etat"] == "ACTIVE"
    assert any(n["message"] == "Nouvelle réservation" for n in client.get("/auth/notifications", headers=ph).json())
    assert client.get("/auth/notifications", headers=patient).json() == []
    assert client.get("/auth/notifications").status_code == 401
    assert client.get("/officine", headers=patient).status_code == 403


def test_retirer_un_medicament_de_l_affichage(client, db):
    ph = connecter_pharmacien(client)
    patient = connecter_patient(client)
    url = "/officine/stocks/med-glucophage-850/affichage"
    assert client.post(url, headers=patient, json={"affiche": False}).status_code == 403
    assert client.post(url, headers=ph, json={"affiche": False}).status_code == 200
    synchroniser_stocks(db)  # la synchro ne doit pas republier
    r = client.post("/reservations", headers=patient,
                    json={"officineId": "off-ben-salah", "lignes": [{"medicamentId": "med-glucophage-850", "quantite": 1}]})
    assert r.status_code == 409
    ligne = next(s for s in client.get("/officine/stocks", headers=ph).json() if s["medicamentId"] == "med-glucophage-850")
    assert ligne["masque"] is True
    client.post(url, headers=ph, json={"affiche": True})
    r = client.get("/recherche", params={"medicaments": "med-glucophage-850", "gouvernorat": "Ariana"}).json()
    assert "off-ben-salah" in r["parMedicament"]["med-glucophage-850"]
