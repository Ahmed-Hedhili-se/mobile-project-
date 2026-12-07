"""DS5 · Inscrire son officine, DS6 · synchronisation et alertes."""
import json

from conftest import connecter_patient
from rxcare import services, taches

INSCRIPTION = {
    "numeroOrdre": "ORD-3001", "email": "nouvelle@example.tn", "titulaire": "Sami Ben Salah",
    "nomOfficine": "Pharmacie Ben Salah", "adresse": "Raoued", "gouvernorat": "Ariana", "delegation": "Raoued",
    "latitude": 36.94, "longitude": 10.18, "horaires": [{"jourSemaine": 1, "ouverture": "08:00", "fermeture": "20:00"}],
    "nomLogiciel": "LogiPharm", "cleAPI": "cle-ben-salah", "motDePasse": "un-mot-de-passe",
}


def test_unicite_ordre_et_email(client):
    assert client.post("/officines/verifier-unicite", json={"numeroOrdre": "ORD-1042", "email": "x@example.tn"}).status_code == 409
    assert client.post("/officines/verifier-unicite", json={"numeroOrdre": "ORD-9", "email": "x@example.tn"}).status_code == 200


def test_inscription_une_reponse_puis_validation_en_notification(client, db):
    r = client.post("/officines", json=INSCRIPTION)
    assert r.status_code == 202 and r.json()["etat"] == "EN_VERIFICATION"
    off = db.officines.find_one({"_id": r.json()["officineId"]})
    ph = db.pharmaciens.find_one({"email": "nouvelle@example.tn"})
    assert "cle-ben-salah" not in json.dumps(off, default=str)  # clé API chiffrée
    assert ph["motDePasseHash"].startswith("scrypt$")  # compte pharmacien créé, mot de passe haché
    assert off["etat"] == "ACTIVE"  # vérification faite en tâche de fond
    assert db.stocks.count_documents({"officineId": off["_id"]}) == 4  # le code inconnu est ignoré
    assert db.notifications.find_one({"destinataire": f"officine:{off['_id']}"})["message"] == "Votre officine est validée"


def test_identite_differente_refusee(client, db):
    r = client.post("/officines", json={**INSCRIPTION, "titulaire": "Quelqu'un d'autre"})
    assert db.officines.find_one({"_id": r.json()["officineId"]})["etat"] == "REFUSEE"


def test_cle_inconnue_refusee(client, db):
    r = client.post("/officines", json={**INSCRIPTION, "cleAPI": "cle-inexistante"})
    off = db.officines.find_one({"_id": r.json()["officineId"]})
    assert off["etat"] == "REFUSEE" and off["motifRefus"] == "clé invalide"


def test_synchro_met_a_jour_et_declenche_l_alerte_une_fois(client, db, tmp_path):
    p = connecter_patient(client)
    client.post("/alertes", headers=p, json={"medicamentId": "med-ventoline-100", "gouvernorat": "Ariana", "delegation": "Raoued"})
    # El Ghazela n'a plus de Ventoline, Ben Salah en reçoit 5
    for cle, f in (("cle-ben-salah", {"6190000000035": 5}), ("cle-el-ghazela", {"6190000000035": 0})):
        data = json.load(open(f"{services.config.DOSSIER_EDITEUR}/{cle}.json", encoding="utf-8"))
        for prod in data["produits"]:
            prod["quantite"] = f.get(prod["codeProduit"], prod["quantite"])
        (tmp_path / f"{cle}.json").write_text(json.dumps(data), encoding="utf-8")
    editeur = services.EditeurSimule(str(tmp_path))
    bilan = taches.synchroniser_stocks(db, editeur)
    assert bilan == {"ok": 2, "injoignables": 0, "alertes": 1}
    assert db.stocks.find_one({"officineId": "off-ben-salah", "medicamentId": "med-ventoline-100"})["quantite"] == 5
    assert taches.synchroniser_stocks(db, editeur)["alertes"] == 0  # une seule fois


def test_api_injoignable_garde_le_dernier_stock(db, tmp_path):
    (tmp_path / "cle-ben-salah.json").write_text('{"indisponible": true}', encoding="utf-8")
    avant = db.stocks.find_one({"officineId": "off-ben-salah", "medicamentId": "med-glucophage-850"})
    bilan = taches.synchroniser_stocks(db, services.EditeurSimule(str(tmp_path)))
    assert bilan["injoignables"] == 2  # le dossier temporaire n'a pas la clé El Ghazela non plus
    assert db.stocks.find_one({"_id": avant["_id"]}) == avant
