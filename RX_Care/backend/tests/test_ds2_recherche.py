"""DS2 · Rechercher un médicament (sans compte)."""
from conftest import RAOUED, connecter_patient

GLU, AML, VEN, AUG = "med-glucophage-850", "med-amlor-5", "med-ventoline-100", "med-augmentin-1g"


def test_recherche_sans_compte_et_trouvee_en_partie(client, db):
    r = client.get("/recherche", params={"medicaments": f"{GLU},{VEN}", **RAOUED, "rayonKm": 8}).json()
    # Ben Salah (la plus proche) n'a pas de Ventoline ; El Ghazela a les deux : elle passe en tête
    assert [o["officine"]["nom"] for o in r["officines"]] == ["Pharmacie El Ghazela", "Pharmacie Ben Salah"]
    assert r["officines"][0]["couverture"] == "2/2" and r["officines"][1]["couverture"] == "1/2"
    assert r["officines"][1]["lignes"][VEN]["niveau"] == "RUPTURE"
    assert r["enRupture"] == []
    assert db.recherches.count_documents({}) == 2  # une trace par médicament (statistiques)


def test_rupture_dans_la_zone_puis_elargir(client):
    r = client.get("/recherche", params={"medicaments": AUG, **RAOUED, "rayonKm": 2}).json()
    assert r["officines"] == [] and r["enRupture"] == [AUG]
    r = client.get("/recherche", params={"medicaments": AUG, **RAOUED, "rayonKm": 10}).json()
    assert r["officines"][0]["officine"]["nom"] == "Pharmacie El Ghazela"


def test_gps_refuse_zone_choisie(client):
    r = client.get("/recherche", params={"medicaments": GLU, "gouvernorat": "Ariana", "delegation": "Raoued"})
    assert r.status_code == 200 and len(r.json()["officines"]) == 2
    assert client.get("/recherche", params={"medicaments": GLU}).status_code == 400


def test_stock_affiche_retire_les_reservations_en_attente_et_confirmees(client):
    # Ben Salah a 6 Glucophage ; deux patients en réservent 2 chacun
    for tel in ("+21622000001", "+21622000002"):
        p = connecter_patient(client, tel)
        assert client.post("/reservations", headers=p, json={"officineId": "off-ben-salah",
                                                             "lignes": [{"medicamentId": GLU, "quantite": 2}]}).status_code == 201
    lignes = lambda: next(o for o in client.get("/recherche", params={"medicaments": GLU, **RAOUED}).json()["officines"]
                          if o["officine"]["id"] == "off-ben-salah")["lignes"][GLU]
    assert lignes()["niveau"] == "PEU_DE_STOCK"  # 6 − 4 = 2
    from conftest import connecter_pharmacien
    ph = connecter_pharmacien(client)
    for r in client.get("/officine/reservations", headers=ph).json():
        client.post(f"/reservations/{r['_id']}/confirmer", headers=ph)
    assert lignes()["niveau"] == "PEU_DE_STOCK"  # toujours 2 : les confirmées restent retirées


def test_analyse_ordonnance_ne_garde_pas_la_photo(client, db):
    r = client.post("/ordonnances/analyse", files={"photo": ("ordo.jpg", b"\xff\xd8 fausse image", "image/jpeg")}).json()
    assert [l["aVerifier"] for l in r["lignes"]] == [False, False, True]
    assert r["lignes"][0]["medicamentId"] == GLU
    assert "ordonnances" not in db.list_collection_names()


def test_alerte_demande_une_identification(client):
    body = {"medicamentId": AUG, "gouvernorat": "Ariana", "delegation": "Raoued"}
    assert client.post("/alertes", json=body).status_code == 401
    assert client.post("/alertes", json=body, headers=connecter_patient(client)).status_code == 201
