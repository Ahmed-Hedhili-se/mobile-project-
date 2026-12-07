/// Appels à l'API RX Care et sessions (patient et pharmacien).
library;

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'langue.dart';

// 10.0.2.2 = l'ordinateur hôte vu depuis l'émulateur Android.
// Vrai téléphone : flutter run --dart-define=API_URL=http://192.168.1.20:8000
const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'http://10.0.2.2:8000');

enum Role { patient, pharmacien }

class ApiErreur implements Exception {
  ApiErreur(this.message, [this.statut]);
  final String message;
  final int? statut;
  @override
  String toString() => message;
}

class Api {
  Api._();
  static final instance = Api._();

  /// Remplacé dans les tests.
  http.Client client = http.Client();
  late SharedPreferences prefs;

  Future<void> initialiser() async => prefs = await SharedPreferences.getInstance();

  String? jeton(Role r) => prefs.getString('jeton.${r.name}');
  String? nom(Role r) => prefs.getString('nom.${r.name}');
  bool connecte(Role r) => jeton(r) != null;

  Future<void> ouvrirSession(Role r, String jeton, String nom) async {
    await prefs.setString('jeton.${r.name}', jeton);
    await prefs.setString('nom.${r.name}', nom);
  }

  Future<void> fermerSession(Role r) async {
    await prefs.remove('jeton.${r.name}');
    await prefs.remove('nom.${r.name}');
  }

  Future<dynamic> get(String chemin, {Role? role, Map<String, String>? query}) =>
      _envoyer(http.Request('GET', _uri(chemin, query)), role);

  Future<dynamic> post(String chemin, {Object? corps, Role? role}) {
    final requete = http.Request('POST', _uri(chemin));
    if (corps != null) {
      requete.headers['Content-Type'] = 'application/json';
      requete.body = jsonEncode(corps);
    }
    return _envoyer(requete, role);
  }

  Future<dynamic> envoyerPhoto(String chemin, List<int> octets) {
    final requete = http.MultipartRequest('POST', _uri(chemin))
      ..files.add(http.MultipartFile.fromBytes('photo', octets, filename: 'ordonnance.jpg'));
    return _envoyer(requete, null);
  }

  Uri _uri(String chemin, [Map<String, String>? query]) =>
      Uri.parse('$apiUrl$chemin').replace(queryParameters: query);

  Future<dynamic> _envoyer(http.BaseRequest requete, Role? role) async {
    if (role != null) {
      final j = jeton(role);
      if (j == null) throw ApiErreur(tr('Connectez-vous pour continuer'), 401);
      requete.headers['Authorization'] = 'Bearer $j';
    }
    final http.Response reponse;
    try {
      reponse = await http.Response.fromStream(
              await client.send(requete).timeout(const Duration(seconds: 15)))
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      throw ApiErreur(tr('Serveur injoignable ({url})', {'url': apiUrl}));
    }
    dynamic donnees;
    try {
      donnees = jsonDecode(utf8.decode(reponse.bodyBytes));
    } catch (_) {
      donnees = null;
    }
    if (reponse.statusCode >= 400) {
      if (reponse.statusCode == 401 && role != null) await fermerSession(role);
      final detail = donnees is Map ? donnees['detail'] : null;
      throw ApiErreur(
        detail is String
            ? detail
            : reponse.statusCode == 422
                ? tr('Vérifiez les champs saisis')
                : tr('Erreur du serveur ({code})', {'code': reponse.statusCode}),
        reponse.statusCode,
      );
    }
    return donnees;
  }
}

final api = Api.instance;

/// Le serveur renvoie des dates UTC sans fuseau.
DateTime dateServeur(String s) => DateTime.parse(s.endsWith('Z') ? s : '${s}Z').toLocal();

String heure(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String dateCourte(String s) {
  final d = dateServeur(s);
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')} ${heure(d)}';
}

/// « 14 min », « 1 h 05 » ou « délai dépassé ».
String tempsRestant(String limite, [DateTime? maintenant]) {
  final reste = dateServeur(limite).difference(maintenant ?? DateTime.now());
  if (reste.isNegative) return tr('délai dépassé');
  final minutes = (reste.inSeconds / 60).ceil();
  if (minutes < 60) return tr('{n} min', {'n': minutes});
  return tr('{h} h {m}', {'h': minutes ~/ 60, 'm': (minutes % 60).toString().padLeft(2, '0')});
}
