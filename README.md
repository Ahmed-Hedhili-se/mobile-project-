# RX Care — MVP

Application mobile qui montre quelles pharmacies proches ont un médicament.
Le patient envoie une demande, les pharmacies de sa zone répondent en un geste, et le patient voit
les réponses en direct. Si personne n'a le médicament, il élargit la zone.

Le périmètre du MVP et la priorisation des fonctionnalités sont décrits dans [docs/MVP.md](docs/MVP.md).

```
RX Care/
├── backend/                API FastAPI + MongoDB
│   ├── app/
│   │   ├── main.py         routes de l'API
│   │   ├── services.py     logique : demandes, réponses, tableau des disponibilités
│   │   ├── zones.py        gouvernorats, délégations, élargissement de la zone
│   │   ├── db.py           connexion MongoDB, index (TTL 48 h, géospatial)
│   │   ├── seed_data.py    catalogue et pharmacies de démonstration
│   │   ├── schemas.py      validation des requêtes
│   │   └── reset.py        remise à zéro de la base
│   ├── tests/test_api.py   8 tests (parcours complet, élargissement…)
│   └── requirements.txt
├── rx_care/                application Flutter
│   ├── lib/
│   │   ├── main.dart
│   │   ├── config.dart     adresse de l'API
│   │   ├── api.dart        client de l'API
│   │   ├── models.dart     objets (médicament, demande, disponibilité…)
│   │   ├── screens/
│   │   │   ├── accueil_screen.dart
│   │   │   ├── patient/     recherche, résultats en direct
│   │   │   └── pharmacien/  choix de la pharmacie, demandes, mes disponibilités
│   │   └── widgets/
│   ├── test/widget_test.dart
│   ├── android/app/src/main/AndroidManifest.xml   (accès réseau déjà configuré)
│   └── pubspec.yaml
├── demarrer_api.ps1        lance l'API en une commande
└── docs/MVP.md             périmètre du MVP
```

## Prérequis

Flutter, Android Studio (avec un émulateur), Python 3.12 et MongoDB doivent être installés :
voir les parties A à C du **Manuel d'installation RX Care**.

> **Conseil :** OneDrive verrouille parfois les fichiers de compilation et Flutter n'aime pas les espaces
> dans les chemins. Pour développer, copiez le projet dans un dossier local, par exemple `C:\dev\RX_Care` :
>
> ```powershell
> Copy-Item -Recurse "$env:USERPROFILE\OneDrive - SUPCOM\Bureau\RX Care" C:\dev\RX_Care
> cd C:\dev\RX_Care
> ```

## 1. Lancer l'API

Vérifiez que MongoDB tourne (`Get-Service MongoDB` → *Running*), puis :

```powershell
cd backend
python -m venv .venv                    # une seule fois
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt         # une seule fois
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

Ou, depuis la racine du projet : `.\demarrer_api.ps1`.

Au premier lancement, l'API crée la base `rxcare` avec **30 médicaments** et **69 pharmacies de démonstration**
du Grand Tunis. Documentation interactive : <http://localhost:8000/docs>.

| Commande (dans `backend`, venv activé) | Rôle |
|---|---|
| `python -m pytest` | Lance les 8 tests de l'API |
| `python -m app.reset` | Remet la base à zéro (efface demandes et disponibilités) |

## 2. Lancer l'application

Dans un **second terminal** :

```powershell
cd rx_care
flutter create --org tn.supcom --project-name rx_care --platforms android,ios,web .
flutter pub get
flutter test
```

`flutter create .` ajoute les fichiers générés (Gradle, icônes, iOS, web) **sans écraser** le code
déjà présent (`lib/`, `test/`, `pubspec.yaml`, `AndroidManifest.xml`).

Puis lancez l'application :

| Où | Commande |
|---|---|
| Émulateur Android | `flutter run` (ou F5 dans VS Code) |
| Chrome (le plus rapide pour tester) | `flutter run -d chrome` |
| Vrai téléphone Android | `flutter run --dart-define=API_URL=http://<IP-du-PC>:8000` |

Pour un vrai téléphone : même Wi-Fi que le PC, adresse IP du PC avec `ipconfig`, et port 8000 ouvert
(PowerShell administrateur) :
`New-NetFirewallRule -DisplayName "RX Care API" -Direction Inbound -LocalPort 8000 -Protocol TCP -Action Allow`

## 3. Démonstration (patient + pharmacien)

Lancez l'application deux fois : sur l'émulateur (patient) et dans Chrome (pharmacien).

1. **Patient** : *Je cherche un médicament* → Ariana → Ariana Ville → *Metformine 850 mg*.
   La demande part vers les 3 pharmacies d'Ariana Ville.
2. **Pharmacien** : *Je suis pharmacien* → Ariana → Ariana Ville → une pharmacie.
   La demande apparaît dans l'onglet *Demandes* (rafraîchi toutes les 5 s) → **Disponible**.
3. **Patient** : la pharmacie apparaît sur le tableau avec sa distance et l'heure de confirmation.
4. **Patient** : cherchez *Insuline glargine* → personne dans la délégation → **Élargir à : Gouvernorat de l'Ariana**.
   (Pour qu'une pharmacie l'ait, le pharmacien d'une autre délégation peut la publier avec **Déclarer**.)
5. **Pharmacien** : onglet *Mes disponibilités* → **Plus disponible** → la pharmacie disparaît chez le patient.

## API

| Méthode | Route | Rôle |
|---|---|---|
| GET | `/api/zones` | Gouvernorats et délégations |
| GET | `/api/medicaments?q=` | Recherche dans le catalogue (sans accents) |
| GET | `/api/pharmacies?delegation=` | Pharmacies d'une délégation |
| POST | `/api/demandes` | Le patient envoie une demande |
| GET | `/api/demandes/{id}` | Suivi : réponses et tableau des disponibilités, trié par distance |
| POST | `/api/demandes/{id}/elargir` | Délégation → gouvernorat → voisins → toute la Tunisie |
| GET | `/api/pharmacies/{id}/demandes` | Demandes de la zone en attente de réponse |
| POST | `/api/pharmacies/{id}/reponses` | Réponse : `disponible`, `partiel` ou `non` |
| GET | `/api/pharmacies/{id}/disponibilites` | Disponibilités publiées par la pharmacie |
| PUT | `/api/pharmacies/{id}/disponibilites/{medicament}` | Publier / reconfirmer (48 h) |
| DELETE | `/api/pharmacies/{id}/disponibilites/{medicament}` | « Plus disponible » |

## Limites assumées du MVP

- Les pharmacies et leurs positions sont **fictives** (démonstration).
- Le pharmacien choisit sa pharmacie dans une liste : pas encore de compte ni de mot de passe.
- Les écrans se rafraîchissent toutes les 5 secondes ; les notifications push (FCM) viendront ensuite.
- Pas encore de GPS, de carte, ni de lecture d'ordonnance par photo.
