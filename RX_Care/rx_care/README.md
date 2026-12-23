# RX Care — application Flutter

Espaces patient et pharmacien, branchés sur l'API de `../backend` (règles de la semaine 4).

## Lancer

1. MongoDB sur `localhost:27017`, puis dans `../backend` : `python seed.py --reset` et
   `uvicorn main:app --reload --host 0.0.0.0` (voir `../backend/README.md`).
2. Ici :

```powershell
flutter pub get
flutter run                                                    # émulateur Android
flutter run --dart-define=API_URL=http://192.168.1.20:8000     # vrai téléphone (IP du PC)
```

## Scénario de démonstration

1. Patient : rechercher « Glucophage », choisir la zone Raoued, ouvrir Pharmacie Ben Salah, Réserver.
2. Saisir un numéro à 8 chiffres ; le code SMS s'affiche dans la console du serveur.
3. Pharmacien (`sami.bensalah.rx@gmail.com` / `motdepasse123`) : Demandes → ouvrir la demande → Confirmer la réservation.
4. Patient : la réservation affiche le QR code.
5. Pharmacien : Comptoir → scanner (ou saisir le code affiché sous le QR) → Remis au patient.

Sur émulateur, la position GPS par défaut est hors de Tunisie : choisir la zone à la main,
ou régler la position dans l'émulateur (36.944, 10.183).

## Organisation

```
lib/api.dart          appels HTTP, sessions
lib/commun.dart       thème (clair et sombre), réglages, composants partagés
lib/widgets/          système visuel : logo, tuiles, sélecteurs, barre de navigation
assets/fonts/         police Plus Jakarta Sans (licence OFL)
tool/icone.dart       génère les icônes Android et iOS à partir du logo
lib/connexion.dart    connexion et création de compte patient (SMS, code à 6 chiffres), connexion pharmacien
lib/langue.dart       français et derja tunisienne (écriture arabe, de droite à gauche)
lib/patient/          accueil, scanner, recherche, réservations, profil
lib/pharmacien/       inscription en 3 étapes, demandes, réponse, disponibilités, comptoir, officine
```

## Langues

Français par défaut ; la derja se choisit sur l'écran d'accueil (FR | تونسي), dans le Profil ou dans l'onglet Pharmacie.
Tout texte affiché passe par `tr('Texte français')` et a sa traduction dans `lib/langue.dart` :
`test/langue_test.dart` échoue s'il en manque une. Les messages venant du serveur restent en français.

## Tests

`flutter analyze` puis `flutter test`.

Après une modification du logo (`PeintreMarque`) : `flutter test tool/icone.dart` régénère les icônes.

## Pas encore fait

- SMS, notifications push (FCM), lecture IA de l'ordonnance et API de l'éditeur : simulés côté serveur.
- Arabe (droite à gauche), tableau de bord (V2).
- Écarts avec les maquettes de la semaine 3 : pas de bouton « Appeler » (aucun numéro dans les données),
  pas de pharmacie de garde ni d'élargissement automatique, cartes d'illustration dessinées.
- Production : `RXCARE_SECRET` à changer, HTTPS (l'app autorise encore `http://`, voir `usesCleartextTraffic` dans `android/app/src/main/AndroidManifest.xml`),
  limite d'essais sur la connexion pharmacien, signature de l'APK.
