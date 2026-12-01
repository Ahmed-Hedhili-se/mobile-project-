# RX Care

Application mobile pour trouver un médicament dans les pharmacies proches et le réserver.
Le patient cherche sans compte (nom, voix ou ordonnance scannée) et voit le niveau de stock de
chaque officine. Pour réserver, il se connecte : le pharmacien a 15 min pour confirmer, puis le
patient a 2 h pour retirer avec son QR code.

```
backend/app/     API FastAPI + MongoDB
rx_care/lib/     application Flutter (patient et pharmacien)
backend/tests/   tests de l'API
rx_care/test/    tests de l'application
```

## Conformité aux diagrammes de séquence

| Diagramme | Serveur | Application |
|---|---|---|
| DS1 S'inscrire (patient) : code SMS, prénom, mot de passe | `auth.py` | `widgets/connexion.dart` |
| DS2 Se connecter (téléphone ou e-mail + mot de passe) | `auth.py`, `pharmacien.py` | `widgets/connexion.dart`, `pharmacien_accueil_screen.dart` |
| DS3 Consulter la disponibilité, alerte sans compte | `recherche.py`, `alertes.py`, `ocr.py` | `ordonnance_screen.dart`, `resultats_ordonnance_screen.dart`, `resultats_screen.dart` |
| DS4 Réserver | `reservations.py` | `reserver_sheet.dart`, `reservation_screen.dart`, `officine_screen.dart` |
| DS5 Scanner le QR (un scan valide → RETIRÉE) | `reservations.verifier_qr` | `scan_screen.dart` |
| DS6 Inscrire son officine (EN_VÉRIFICATION → ACTIVE ou REFUSÉE) | `pharmacien.inscrire` | `inscription_screen.dart` |
| DS7 Stock affiché = stock lu − en attente, toutes les 5 min | `stock.py`, horloge de `main.py` | |
| DS8 Délais : 15 min → ANNULÉE, 2 h → EXPIRÉE | `reservations.mettre_a_jour_statuts`, horloge de `main.py` | |

Écarts et services simulés :

- **Lecture de l'ordonnance (DS3, étape 3)** : le diagramme la place dans l'application ; elle est
  faite par le serveur (l'image n'est pas conservée), ce qui fonctionne aussi sur le web.
  Voir « Lecture d'ordonnance » ci-dessous.
- **Service SMS** : simulé, le code s'affiche dans l'application (`RXCARE_SMS_DEMO=0` pour le masquer).
- **Notifications push** : pas encore de FCM. L'application interroge le serveur ; le « jeton de
  l'appareil » est un identifiant aléatoire créé par l'application.
- **Cartographie** : plan dessiné par l'application ; l'itinéraire s'ouvre dans Google Maps.
- **Position** : le centre de la délégation choisie (pas de GPS).
- **Logiciel de l'officine** : simulé (`logiciel_officine.py`). Une clé valide commence par `RO-`.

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
| `python -m pytest` | Lance les tests de l'API |
| `python -m app.reset` | Remet la base à zéro |

Une base créée par l'ancienne version est remise à zéro automatiquement au premier lancement.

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

## Lecture d'ordonnance

Deux lecteurs, essayés dans l'ordre (`backend/app/ocr.py`) :

1. **Modèle de vision** (`vision.py`), si `ANTHROPIC_API_KEY` est définie : il lit la photo, y compris
   l'écriture manuscrite, et renvoie des lignes structurées (nom, dosage, quantité).
2. **OCR local** (RapidOCR), sinon, ou si le modèle échoue ou ne trouve rien.

Dans les deux cas, les lignes sont rapprochées du catalogue : un médicament absent du catalogue
est ignoré, et le patient confirme chaque ligne dans l'application (« À vérifier » si la lecture est
incertaine).

```powershell
$env:ANTHROPIC_API_KEY = "sk-ant-..."       # active le modèle de vision
$env:RXCARE_VISION_MODEL = "claude-sonnet-5-5"   # facultatif
$env:RXCARE_VISION = "0"                    # coupe le modèle même avec une clé
```

**Confidentialité** : sans clé, aucune image ne quitte le serveur. Avec une clé, la photo de
l'ordonnance est envoyée au service du modèle (l'image seule, sans numéro ni nom) ; elle n'est jamais
enregistrée par RX Care. À indiquer au patient avant la mise en production.

## 3. Démonstration (patient + pharmacien)

Lancez l'application deux fois : sur l'émulateur (patient) et dans Chrome (pharmacien).

Comptes de démonstration des officines : `officine1@demo.rxcare.tn` (puis 2, 3…), mot de passe
`demo1234`. La liste est dans l'écran *Je suis pharmacien*.

1. **Patient** : *Je cherche un médicament* → cherchez *Metformine 850 mg* (sans compte).
2. **Patient** : *Réserver* → *S'inscrire* (numéro, code affiché, prénom, mot de passe).
3. **Pharmacien** : connectez l'officine choisie → « Nouvelle réservation » → **Confirmer**.
4. **Patient** : le QR code apparaît (2 h).
5. **Pharmacien** : **Scanner un QR** (ou taper le code) → « Remis au patient ».
6. **Ordonnance** : scannez une image de `docs/ordonnances_demo/` → *Rechercher dans les pharmacies*.
7. **Inscription d'une officine** : *Inscrire mon officine*, avec un numéro proposé et la clé démo.

La documentation de l'API est sur <http://localhost:8000/docs>.

## Avant une mise en production

- Retirer les routes `/api/demo/*` (elles publient les mots de passe de démonstration).
- Brancher un service SMS, FCM et la vraie API des logiciels d'officine ; chiffrer la clé de lecture.
- Passer en HTTPS, restreindre CORS, limiter le débit des envois de SMS.
- Ajouter la réinitialisation du mot de passe (absente des diagrammes).
- Les pharmacies et leurs positions sont **fictives**.
