# RX Care

**Trouver son médicament dans les pharmacies proches, le réserver, et le retirer au comptoir avec un QR code.**

Dépôt GitHub : **https://github.com/Ahmed-Hedhili-se/mobile-project-**

RX Care est une application mobile Android (Flutter) reliée à un serveur FastAPI et à une base MongoDB.
Le patient voit quelles pharmacies autour de lui ont ses médicaments en stock, réserve, et n'a plus qu'un trajet à faire.
Le pharmacien reçoit la demande, la confirme en 15 minutes et remet les boîtes au comptoir après avoir scanné le QR code.

Projet de développement mobile · SUP'COM · année universitaire 2026/2027 · encadrante : Dr. Maroua Nouioua.

**Équipe RX-care** : Nouha Mansour, Youssef Boukhatem, Walid Bouassida, Mohamed Aziz Weili, Ahmed Hedhili.

- [Télécharger l'APK](#apk)
- [Fonctionnalités](#fonctionnalités)
- [Architecture](#architecture) et [organisation du dépôt](#organisation-du-dépôt)
- [Installer et lancer le backend](#backend--installation-et-exécution)
- [Installer et lancer le frontend](#frontend--installation-et-exécution)
- [Démonstration](#démonstration)

---

## Fonctionnalités

### Espace patient

- **Rechercher sans compte** un ou plusieurs médicaments, par nom.
- **Scanner une ordonnance** : la photo est lue, le patient confirme chaque ligne, puis la photo est supprimée.
- **Pharmacies proches** selon la position GPS (ou une zone choisie à la main), sur une liste et une carte,
  triées par nombre de médicaments disponibles puis par distance. Niveau de stock : disponible, peu de stock, rupture.
- **Réserver** dans une pharmacie. Connexion par numéro de téléphone et code SMS à 6 chiffres, sans mot de passe.
- **Suivre sa réservation** : en attente (la pharmacie a 15 minutes), puis confirmée avec un **QR code de retrait valable 2 heures**.
- Annuler une réservation, créer une **alerte de retour en stock**, recevoir des notifications.
- Application en **français** ou en **derja tunisienne** (écriture arabe, de droite à gauche), thème clair ou sombre.

### Espace pharmacien

- **Inscrire son officine** en 3 étapes (numéro d'Ordre, e-mail, clé API du logiciel de la pharmacie).
- **Demandes** : nouvelles, confirmées, historique. Le patient reste anonyme.
  Confirmer la réservation, ou la refuser avec un motif.
- **Stock** : voir ce que voient les patients, retirer ou republier un médicament, mettre les réservations en pause.
- **Comptoir** : scanner (ou saisir) le QR code du patient, puis « Remis au patient », ou annuler si l'ordonnance n'est pas conforme.

### Côté serveur, automatiquement

- Lecture du stock de chaque pharmacie toutes les 5 minutes (en lecture seule).
- 15 minutes sans réponse → réservation `SANS_REPONSE` ; 2 heures sans retrait → `EXPIREE`. Le stock réservé est rendu.
- Deux patients ne peuvent pas prendre la même dernière boîte : le second reçoit `409`.

---

## Architecture

```
Application Flutter (Android)  ──HTTP + JSON──►  API FastAPI (port 8000)  ──pymongo──►  MongoDB (port 27017)
   RX_Care/rx_care                                 RX_Care/backend                         base « rxcare »
```

| Partie | Technologies | Dossier |
|---|---|---|
| Frontend | Flutter (Dart), http, geolocator, mobile_scanner, flutter_map, qr_flutter | [`RX_Care/rx_care`](https://github.com/Ahmed-Hedhili-se/mobile-project-/tree/main/RX_Care/rx_care) |
| Backend | Python, FastAPI, uvicorn, Pydantic, pymongo | [`RX_Care/backend`](https://github.com/Ahmed-Hedhili-se/mobile-project-/tree/main/RX_Care/backend) |
| Base de données | MongoDB (11 collections) | — |

L'API compte 25 routes, documentées automatiquement sur `http://127.0.0.1:8000/docs`.
Chaque route vient d'un message de nos diagrammes de séquence (DS1 à DS6).
Le détail des routes est dans [`RX_Care/backend/README.md`](https://github.com/Ahmed-Hedhili-se/mobile-project-/blob/main/RX_Care/backend/README.md).

**Simulé pour le projet** : l'envoi des SMS (le code s'affiche dans la console du serveur), les notifications push,
la lecture IA de l'ordonnance et le logiciel de la pharmacie (fichiers JSON dans `RX_Care/backend/data/editeur`).

### Organisation du dépôt

```
README.md                   ce fichier
RX_Care/
  backend/                  serveur FastAPI : main.py, seed.py, rxcare/ (routes, règles, tâches), tests/
  rx_care/                  application Flutter : lib/ (patient/, pharmacien/), test/, android/
docs/
  01_installation/          manuel d'installation de l'environnement
  02_cas_utilisation/       diagrammes de cas d'utilisation (PDF et sources PlantUML)
  03_maquettes/             cas d'utilisation, maquettes et prototypes (semaine 3)
  04_diagrammes/            diagrammes de séquence et de classes, corrigés (semaine 4)
```

| Document | Dossier |
|---|---|
| Manuel d'installation (semaine 1) | [`docs/01_installation`](https://github.com/Ahmed-Hedhili-se/mobile-project-/tree/main/docs/01_installation) |
| Diagrammes de cas d'utilisation, sources PlantUML | [`docs/02_cas_utilisation`](https://github.com/Ahmed-Hedhili-se/mobile-project-/tree/main/docs/02_cas_utilisation) |
| Cas d'utilisation, maquettes et prototypes (semaine 3) | [`docs/03_maquettes`](https://github.com/Ahmed-Hedhili-se/mobile-project-/tree/main/docs/03_maquettes) |
| Diagrammes de séquence et de classes, version finale et corrections en couleur (semaine 4) | [`docs/04_diagrammes`](https://github.com/Ahmed-Hedhili-se/mobile-project-/tree/main/docs/04_diagrammes) |

---

## Prérequis

| Outil | Version testée | Pour |
|---|---|---|
| Python | 3.10 ou plus (testé avec 3.13) | backend |
| MongoDB Community Server | 6 ou plus (testé avec 8.0) | backend |
| Flutter SDK (canal stable) | Dart 3.13 ou plus (testé avec Flutter 3.50) | frontend |
| JDK | 17 ou plus (testé avec 21) | compilation Android |
| Android SDK + émulateur | Android 14 ou plus, image x86_64 | lancer l'application |

Android Studio installe le SDK Android et l'émulateur. Ensuite, `flutter doctor` vérifie que tout est en place.

---

## Backend : installation et exécution

Toutes les commandes sont pour **Windows PowerShell**, dans le dossier `RX_Care/backend`.

**1. Lancer MongoDB** sur `localhost:27017` (service Windows MongoDB, ou `mongod --dbpath <dossier>`).
Pour utiliser une autre adresse, définir la variable `MONGO_URL`.

**2. Installer** (une seule fois) :

```powershell
cd RX_Care\backend
python -m venv .venv
.venv\Scripts\activate             # Linux / macOS : source .venv/bin/activate
pip install -r requirements.txt
```

**3. Remplir la base** avec les données de démonstration (5 médicaments, 2 pharmacies, la patiente Amel) :

```powershell
python seed.py --reset
```

**4. Lancer le serveur** :

```powershell
$env:RXCARE_CODE_DEMO="123456"     # code SMS fixe, seulement pour le numéro de démo 22418375
uvicorn main:app --reload --host 0.0.0.0
```

Le serveur est prêt quand la console affiche `Application startup complete`.
Vérification : `http://127.0.0.1:8000` répond `{"service":"RX Care API","statut":"en ligne"}`,
et `http://127.0.0.1:8000/docs` liste toutes les routes.
`--host 0.0.0.0` permet à l'émulateur et à un vrai téléphone de joindre le serveur.

**Tests** (34 tests, sans MongoDB : ils utilisent une base simulée en mémoire) :

```powershell
python -m pytest -q tests
```

---

## Frontend : installation et exécution

Dans le dossier `RX_Care/rx_care`. **Le backend doit déjà tourner.**

**1. Installer les dépendances** :

```powershell
cd RX_Care\rx_care
flutter doctor        # vérifie Flutter, le SDK Android et le JDK
flutter pub get
```

**2. Démarrer un émulateur Android** (Android Studio → Device Manager), puis lancer l'application :

```powershell
flutter run
```

Sur l'émulateur, l'application joint le PC à l'adresse `http://10.0.2.2:8000` (réglage par défaut).

**Sur un vrai téléphone** (même Wi-Fi que le PC), donner l'adresse IP du PC :

```powershell
flutter run --dart-define=API_URL=http://192.168.1.20:8000
```

Pendant l'exécution : `r` recharge le code à chaud, `R` redémarre l'application, `q` quitte.

**Tests** (11 tests) :

```powershell
flutter analyze
flutter test
```

**Construire l'APK** :

```powershell
flutter build apk --release                                              # pour l'émulateur
flutter build apk --release --dart-define=API_URL=http://192.168.1.20:8000   # pour un vrai téléphone
```

Le fichier est créé dans `build/app/outputs/flutter-apk/app-release.apk`.

---

## APK

**[Télécharger RX_Care.apk](https://github.com/Ahmed-Hedhili-se/mobile-project-/releases/latest/download/RX_Care.apk)**
(page [Releases](https://github.com/Ahmed-Hedhili-se/mobile-project-/releases) du dépôt).

1. Lancer le backend (voir plus haut).
2. Installer l'APK sur un **émulateur Android** : glisser le fichier sur la fenêtre de l'émulateur,
   ou `adb install RX_Care.apk`.
3. Ouvrir **RX Care**.

Cet APK joint le serveur à l'adresse `http://10.0.2.2:8000`, c'est-à-dire le PC qui fait tourner l'émulateur.
Pour un vrai téléphone, construire un APK avec l'adresse IP du PC (voir « Construire l'APK »).
Sur l'émulateur, la position GPS par défaut est hors de Tunisie : choisir la zone à la main,
ou régler la position de l'émulateur sur Raoued (36.930, 10.183) : bouton ⋯ → Location → Set location.

---

## Démonstration

| Rôle | Identifiants |
|---|---|
| Patient | numéro `22418375`, code SMS `123456` (serveur lancé avec `RXCARE_CODE_DEMO`) |
| Pharmacien | `sami.bensalah.rx@gmail.com` / `motdepasse123` |

1. **Patient** : Scanner une ordonnance → Galerie → photo d'une ordonnance (3 médicaments lus ; la lecture est simulée),
   ou rechercher « Glucophage » à la main.
2. **Patient** : Utiliser ma position (ou choisir la zone Raoued) → les pharmacies à moins de 5 km, en liste et sur la carte.
3. **Patient** : ouvrir la Pharmacie Ben Salah → Réserver → se connecter avec le numéro et le code SMS.
4. **Pharmacien** : Demandes → ouvrir la demande → Confirmer la réservation.
5. **Patient** : Demandes → la réservation affiche le QR code (l'écran se met à jour toutes les 5 secondes).
6. **Pharmacien** : Comptoir → scanner le QR, ou saisir le code affiché dessous → Vérifier le code → Remis au patient.

Pour recommencer la démonstration avec des données neuves : `python seed.py --reset`.
