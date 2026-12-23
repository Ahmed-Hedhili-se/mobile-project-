# RX Care — serveur (FastAPI + MongoDB)

Semaine 4 : les routes viennent directement des diagrammes de séquence corrigés (DS1 à DS6).
Les points de semaine 1 (`/` et `/api/test-connexion`) fonctionnent toujours.

## Lancer

```bash
cd backend
python -m venv .venv
.venv\Scripts\activate            # Windows   (Linux/macOS : source .venv/bin/activate)
pip install -r requirements.txt
python seed.py --reset            # 5 médicaments, 2 officines (Raoued, El Ghazela)
uvicorn main:app --reload         # puis http://127.0.0.1:8000/docs
```

MongoDB doit tourner sur `mongodb://localhost:27017` (ou définir `MONGO_URL`).
Connexion pharmacien de démonstration : `sami.bensalah.rx@gmail.com` / `motdepasse123`.

Patient de démonstration : Amel, numéro `22418375`. Le code SMS s'affiche dans la console ;
pour une démo, lancer le serveur avec un code fixe valable pour ce seul numéro :
`$env:RXCARE_CODE_DEMO="123456"; uvicorn main:app --reload --host 0.0.0.0` (jamais en production).
En développement, le code SMS s'affiche dans la console du serveur (`[SMS simulé]`).

## Tests

```bash
python -m pytest -q tests         # 34 tests, base MongoDB simulée (mongomock), pas besoin de MongoDB
```

## Routes

| Route | Diagramme | Règle codée |
|---|---|---|
| `POST /auth/code` | DS1 demanderCode | code haché, valable 5 min, renvoi après 60 s |
| `POST /auth/verifier` | DS1 vérifierCode | 5 essais au plus, usage unique |
| `POST /auth/compte` | DS1 créerCompte | prénom demandé à la première connexion |
| `POST /auth/pharmacien/connexion` | UCD Se connecter | e-mail + mot de passe (scrypt) |
| `GET /zones`, `GET /officine`, `GET /auth/notifications`, `GET /reservations/moi` | application | lectures utilisées par les écrans |
| `GET /officine/stocks`, `POST /officine/stocks/{id}/affichage` | écran E13 | le pharmacien retire ou republie un médicament ; la synchro garde ce choix |
| `POST /ordonnances/analyse` | DS2 analyserOrdonnance | IA simulée, photo jamais conservée |
| `GET /recherche` | DS2 rechercher | sans compte ; stock disponible = lu − réservé ; couverture puis distance ; trace `recherches` |
| `POST /alertes` | DS2 créerAlerte | patient identifié |
| `POST /reservations` | DS3 créerRéservation | plafond ordonnance, une réservation active par médicament, réservation atomique de toutes les lignes |
| `POST /reservations/{id}/confirmer` | DS3 confirmer | seulement si EN_ATTENTE, QR = jeton aléatoire, retrait 2 h |
| `POST /reservations/{id}/refuser` | DS3 refuser | motif obligatoire, stock libéré |
| `POST /reservations/{id}/annuler` | UCD Annuler | patient, réservation active |
| `POST /qr/verifier` | DS4 vérifierQR | officine lue dans le jeton ; refus si expiré, déjà retiré ou autre officine |
| `POST /reservations/{id}/cloturer` | DS4 clôturer | RETIREE, stock libéré |
| `POST /reservations/{id}/annuler-comptoir` | DS4 | ordonnance non conforme, motif |
| `POST /officines/verifier-unicite` | DS5 étape 1 | n° d'Ordre et e-mail uniques |
| `POST /officines` | DS5 inscrire | compte pharmacien, clé API chiffrée, une réponse puis vérification en tâche de fond |
| `POST /officine/pause` | UCD Mettre en pause | réservations refusées pendant la pause |
| tâches `rxcare/taches.py` | DS6 | synchro 5 min, alertes, 15 min → SANS_REPONSE, 2 h → EXPIREE |

## Organisation

```
main.py               application (routes de semaine 1 + branchement des routes RX Care)
seed.py               données de démonstration
rxcare/regles.py      délais, plafonds, seuils : les valeurs des diagrammes au même endroit
rxcare/stock.py       stock disponible, niveaux, réservation conditionnelle
rxcare/reservations.py  cycle de vie (transitions conditionnelles)
rxcare/taches.py      DS6
rxcare/services.py    SMS, notifications push, API de l'éditeur et IA simulés
rxcare/routes/        une route par message des diagrammes
data/editeur/         API de l'éditeur simulée : un fichier JSON par clé API
tests/                un fichier de tests par diagramme
```

## Simulé pour l'instant

- **SMS** et **notifications push** : affichés dans la console, notifications enregistrées dans `notifications`.
- **API de l'éditeur** : fichiers `data/editeur/<clé>.json`. À remplacer par le client HTTP de l'éditeur choisi.
- **Service IA** : renvoie trois lignes fixes.
- **Codes produit** fictifs (préfixe 619) : à remplacer par le référentiel réel des médicaments.
- La réservation de plusieurs lignes rend les lignes déjà prises si une ligne échoue. Avec MongoDB en replica set, une transaction peut remplacer cette compensation.
