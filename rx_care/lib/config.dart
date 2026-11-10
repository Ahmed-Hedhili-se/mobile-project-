import 'package:flutter/foundation.dart';

/// Adresse de l'API FastAPI.
///
/// Par défaut :
/// - émulateur Android : 10.0.2.2 (l'ordinateur hôte vu depuis l'émulateur) ;
/// - version web servie par l'API (http://localhost:8000/app) : la même adresse ;
/// - Chrome, simulateur iOS, bureau : localhost.
///
/// Sur un vrai téléphone, passer l'adresse IP du PC au lancement :
/// `flutter run --dart-define=API_URL=http://192.168.1.20:8000`
const _apiUrlDefinie = String.fromEnvironment('API_URL');

String get apiUrl {
  if (_apiUrlDefinie.isNotEmpty) return _apiUrlDefinie;
  if (kIsWeb) {
    if (Uri.base.path.startsWith('/app')) return Uri.base.origin;
    return 'http://localhost:8000';
  }
  if (defaultTargetPlatform == TargetPlatform.android) {
    return 'http://10.0.2.2:8000';
  }
  return 'http://localhost:8000';
}

/// Fréquence de rafraîchissement des écrans « en direct ».
/// (Les notifications push FCM remplaceront ce rafraîchissement dans la prochaine version.)
const intervalleRafraichissement = Duration(seconds: 5);
