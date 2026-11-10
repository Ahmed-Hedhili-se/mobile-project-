"""Tests de l'API RX Care (MongoDB doit tourner en local).

Lancer : python -m pytest
"""
import os

os.environ["MONGO_DB"] = "rxcare_test"

import pytest
from fastapi.testclient import TestClient

from app.db import charger_donnees_demo, connecter
from app.main import app


@pytest.fixture()
def client():
    charger_donnees_demo(connecter(), reinitialiser=True)
    with TestClient(app) as c:
        yield c


def pharmacie_de(client, delegation):
    return client.get("/api/pharmacies", params={"delegation": delegation}).json()


def test_api_en_ligne(client):
    r = client.get("/").json()
    assert r["statut"] == "en ligne"
    assert r["medicaments"] == 30
    assert r["pharmacies"] > 50


def test_zones(client):
    zones = client.get("/api/zones").json()
    assert [z["code"] for z in zones] == ["ariana", "tunis", "ben-arous", "manouba"]
    assert any(d["code"] == "ariana-ville" for d in zones[0]["delegations"])


def test_recherche_sans_accents(client):
    noms = [m["nom"] for m in client.get("/api/medicaments", params={"q": "levothyrox"}).json()]
    assert noms == ["Lévothyroxine", "Lévothyroxine"]
    assert client.get("/api/medicaments", params={"q": "metformine 850"}).json()[0]["id"] == "metformine-850"
    assert client.get("/api/medicaments", params={"q": "[*"}).json() == []  # caractères spéciaux sans erreur


def test_demande_validation(client):
    assert client.post("/api/demandes", json={"medicament_id": "inconnu", "delegation": "ariana-ville"}).status_code == 404
    assert client.post("/api/demandes", json={"medicament_id": "metformine-850", "delegation": "paris"}).status_code == 422
    assert client.get("/api/demandes/123").status_code == 404


def test_parcours_complet(client):
    # 1. Le patient d'Ariana Ville cherche la Metformine
    dem = client.post("/api/demandes", json={"medicament_id": "metformine-850", "delegation": "ariana-ville"})
    assert dem.status_code == 201
    dem = dem.json()
    assert dem["niveau"] == 1 and dem["zone"] == "Ariana Ville"
    assert dem["pharmacies_contactees"] == 3
    assert dem["disponibilites"] == []

    ph_ariana = pharmacie_de(client, "ariana-ville")
    ph_marsa = pharmacie_de(client, "la-marsa")

    # 2. Les pharmacies d'Ariana Ville voient la demande, pas celles de La Marsa
    recues = client.get(f"/api/pharmacies/{ph_ariana[0]['id']}/demandes").json()
    assert recues[0]["medicament"]["id"] == "metformine-850" and recues[0]["nb_demandes"] == 1
    assert client.get(f"/api/pharmacies/{ph_marsa[0]['id']}/demandes").json() == []

    # 3. Une pharmacie répond « disponible », une autre « non »
    r = client.post(f"/api/pharmacies/{ph_ariana[0]['id']}/reponses", json={"medicament_id": "metformine-850", "statut": "disponible"})
    assert r.json() == {"ok": True, "demandes_mises_a_jour": 1}
    client.post(f"/api/pharmacies/{ph_ariana[1]['id']}/reponses", json={"medicament_id": "metformine-850", "statut": "non"})

    # 4. Le patient voit la pharmacie sur le tableau, avec sa distance
    suivi = client.get(f"/api/demandes/{dem['id']}").json()
    assert [d["pharmacie_id"] for d in suivi["disponibilites"]] == [ph_ariana[0]["id"]]
    assert suivi["disponibilites"][0]["distance_km"] < 3
    assert suivi["reponses"] == {"total": 2, "disponible": 1, "partiel": 0, "non": 1}

    # 5. La demande ne réapparaît plus chez la pharmacie qui a répondu
    assert client.get(f"/api/pharmacies/{ph_ariana[0]['id']}/demandes").json() == []

    # 6. « Plus disponible » : la pharmacie disparaît du tableau
    client.delete(f"/api/pharmacies/{ph_ariana[0]['id']}/disponibilites/metformine-850")
    assert client.get(f"/api/demandes/{dem['id']}").json()["disponibilites"] == []


def test_elargir_la_zone(client):
    dem = client.post("/api/demandes", json={"medicament_id": "insuline-glargine-100", "delegation": "ariana-ville"}).json()
    ph_soukra = pharmacie_de(client, "la-soukra")[0]
    ph_bardo = pharmacie_de(client, "le-bardo")[0]
    ph_rades = pharmacie_de(client, "rades")[0]

    # La Soukra (même gouvernorat) a l'insuline, mais n'est pas dans la délégation : rien au niveau 1
    client.put(f"/api/pharmacies/{ph_soukra['id']}/disponibilites/insuline-glargine-100", json={"statut": "partiel"})
    client.put(f"/api/pharmacies/{ph_bardo['id']}/disponibilites/insuline-glargine-100", json={"statut": "disponible"})
    client.put(f"/api/pharmacies/{ph_rades['id']}/disponibilites/insuline-glargine-100", json={"statut": "disponible"})
    assert client.get(f"/api/demandes/{dem['id']}").json()["disponibilites"] == []

    niv2 = client.post(f"/api/demandes/{dem['id']}/elargir").json()
    assert niv2["zone"] == "Gouvernorat de l'Ariana" and niv2["zone_suivante"] == "Ariana + gouvernorats voisins"
    assert [d["pharmacie_id"] for d in niv2["disponibilites"]] == [ph_soukra["id"]]

    niv3 = client.post(f"/api/demandes/{dem['id']}/elargir").json()
    ids3 = [d["pharmacie_id"] for d in niv3["disponibilites"]]
    assert ids3[0] == ph_soukra["id"] and ph_bardo["id"] in ids3 and ph_rades["id"] not in ids3  # Ben Arous n'est pas voisin de l'Ariana
    distances = [d["distance_km"] for d in niv3["disponibilites"]]
    assert distances == sorted(distances)

    niv4 = client.post(f"/api/demandes/{dem['id']}/elargir").json()
    assert niv4["zone"] == "Toute la Tunisie" and niv4["zone_suivante"] is None and len(niv4["disponibilites"]) == 3
    assert client.post(f"/api/demandes/{dem['id']}/elargir").status_code == 409

    # Après élargissement, la demande arrive aussi chez une pharmacie de Ben Arous
    autre_rades = pharmacie_de(client, "rades")[1]
    assert client.get(f"/api/pharmacies/{autre_rades['id']}/demandes").json()[0]["medicament"]["id"] == "insuline-glargine-100"


def test_demandes_regroupees_par_medicament(client):
    for _ in range(3):
        client.post("/api/demandes", json={"medicament_id": "salbutamol-100", "delegation": "la-soukra"})
    ph = pharmacie_de(client, "la-soukra")[0]
    recues = client.get(f"/api/pharmacies/{ph['id']}/demandes").json()
    assert len(recues) == 1 and recues[0]["nb_demandes"] == 3
    r = client.post(f"/api/pharmacies/{ph['id']}/reponses", json={"medicament_id": "salbutamol-100", "statut": "partiel"})
    assert r.json()["demandes_mises_a_jour"] == 3
    mes = client.get(f"/api/pharmacies/{ph['id']}/disponibilites").json()
    assert mes[0]["medicament"]["id"] == "salbutamol-100" and mes[0]["statut"] == "partiel"


def test_reponse_invalide(client):
    ph = pharmacie_de(client, "la-soukra")[0]
    r = client.post(f"/api/pharmacies/{ph['id']}/reponses", json={"medicament_id": "salbutamol-100", "statut": "peut-etre"})
    assert r.status_code == 422
    assert client.get("/api/pharmacies/ph-inconnue/demandes").status_code == 404
