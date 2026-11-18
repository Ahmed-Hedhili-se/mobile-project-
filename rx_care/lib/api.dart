import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'config.dart';
import 'i18n.dart';
import 'models.dart';
import 'session.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Réponse à une demande de code SMS. En démonstration, le code est renvoyé par le serveur.
class CodeEnvoye {
  const CodeEnvoye(this.telephone, this.codeDemo);

  final String telephone;
  final String? codeDemo;
}

enum Role { patient, pharmacien }

/// Client de l'API RX Care (FastAPI).
class Api {
  Api({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _base = baseUrl ?? apiUrl;

  final http.Client _client;
  final String _base;

  static const _delai = Duration(seconds: 12);

  // ------------------------------------------------------------ catalogue et recherche

  Future<List<Gouvernorat>> zones() async {
    final data = await _requete('GET', '/api/zones') as List;
    return [for (final g in data) Gouvernorat.fromJson(g as Json)];
  }

  Future<List<Medicament>> medicaments(String recherche) async {
    final data =
        await _requete('GET', '/api/medicaments', query: {'q': recherche})
            as List;
    return [for (final m in data) Medicament.fromJson(m as Json)];
  }

  Future<Recherche> rechercher(
    String medicamentId,
    String delegation, {
    int niveau = 1,
    bool garde = false,
  }) async => Recherche.fromJson(
    await _requete(
          'GET',
          '/api/recherche',
          query: {
            'medicament_id': medicamentId,
            'delegation': delegation,
            'niveau': '$niveau',
            if (garde) 'garde': 'true',
          },
        )
        as Json,
  );

  Future<Garde> garde(String delegation, {int niveau = 2}) async =>
      Garde.fromJson(
        await _requete(
              'GET',
              '/api/garde',
              query: {'delegation': delegation, 'niveau': '$niveau'},
            )
            as Json,
      );

  // ------------------------------------------------------------ ordonnance

  Future<List<LigneLue>> lireOrdonnance(Uint8List image, String nom) async {
    final requete = http.MultipartRequest(
      'POST',
      Uri.parse('$_base/api/ordonnances/lecture'),
    )..files.add(http.MultipartFile.fromBytes('image', image, filename: nom));
    final data =
        await _envoyer(requete, delai: const Duration(seconds: 60)) as Json;
    return [
      for (final l in data['medicaments'] as List) LigneLue.fromJson(l as Json),
    ];
  }

  Future<Ordonnance> confirmerOrdonnance(List<LigneLue> lignes) async =>
      Ordonnance.fromJson(
        await _requete(
              'POST',
              '/api/ordonnances',
              corps: {
                'lignes': [
                  for (final l in lignes)
                    {'medicament_id': l.medicament.id, 'quantite': l.quantite},
                ],
              },
            )
            as Json,
      );

  // ------------------------------------------------------------ connexion

  Future<CodeEnvoye> demanderCode(
    String telephone, {
    String role = 'patient',
  }) async {
    final data =
        await _requete(
              'POST',
              '/api/auth/code',
              corps: {'telephone': telephone, 'role': role},
            )
            as Json;
    return CodeEnvoye(
      data['telephone'] as String,
      data['code_demo'] as String?,
    );
  }

  Future<void> connecterPatient(String telephone, String code) async {
    final data =
        await _requete(
              'POST',
              '/api/auth/patient',
              corps: {
                'telephone': telephone,
                'code': code,
                'langue': session.langue,
              },
            )
            as Json;
    session.connecterPatient(
      data['jeton'] as String,
      data['telephone'] as String,
    );
  }

  Future<Officine> connecterPharmacien(String telephone, String code) async {
    final data =
        await _requete(
              'POST',
              '/api/auth/pharmacien',
              corps: {'telephone': telephone, 'code': code},
            )
            as Json;
    session.connecterPharmacien(data['jeton'] as String);
    return Officine.fromJson(data);
  }

  // ------------------------------------------------------------ réservations (patient)

  Future<Reservation> reserver({
    required Pharmacie pharmacie,
    required Medicament medicament,
    required int quantite,
    required Profil profil,
    String? ordonnanceId,
    String? delegation,
    int niveau = 1,
  }) async => Reservation.fromJson(
    await _requete(
          'POST',
          '/api/reservations',
          role: Role.patient,
          corps: {
            'pharmacie_id': pharmacie.id,
            'medicament_id': medicament.id,
            'quantite': quantite,
            'profil_id': profil.id,
            'profil_nom': profil.nom,
            'ordonnance_id': ?ordonnanceId,
            'delegation': ?delegation,
            'niveau': niveau,
          },
        )
        as Json,
  );

  Future<List<Reservation>> mesReservations() async {
    final data =
        await _requete('GET', '/api/reservations', role: Role.patient) as List;
    return [for (final r in data) Reservation.fromJson(r as Json)];
  }

  Future<Reservation> reservation(String id) async => Reservation.fromJson(
    await _requete('GET', '/api/reservations/$id', role: Role.patient) as Json,
  );

  Future<Reservation> annuler(String id) async => Reservation.fromJson(
    await _requete('POST', '/api/reservations/$id/annuler', role: Role.patient)
        as Json,
  );

  Future<Reservation> recupere(String id) async => Reservation.fromJson(
    await _requete('POST', '/api/reservations/$id/recupere', role: Role.patient)
        as Json,
  );

  Future<List<Pharmacie>> alternatives(String id) async {
    final data =
        await _requete(
              'GET',
              '/api/reservations/$id/alternatives',
              role: Role.patient,
            )
            as List;
    return [for (final p in data) Pharmacie.fromJson(p as Json)];
  }

  // ------------------------------------------------------------ alertes et notifications

  Future<Alerte> suivre(
    Medicament m,
    String delegation,
    int niveau,
    Profil profil,
  ) async => Alerte.fromJson(
    await _requete(
          'POST',
          '/api/alertes',
          role: Role.patient,
          corps: {
            'medicament_id': m.id,
            'delegation': delegation,
            'niveau': niveau,
            'profil_id': profil.id,
            'profil_nom': profil.nom,
          },
        )
        as Json,
  );

  Future<List<Alerte>> alertes() async {
    final data =
        await _requete('GET', '/api/alertes', role: Role.patient) as List;
    return [for (final a in data) Alerte.fromJson(a as Json)];
  }

  Future<void> nePlusSuivre(String id) =>
      _requete('DELETE', '/api/alertes/$id', role: Role.patient);

  Future<Notifications> notifications() async => Notifications.fromJson(
    await _requete('GET', '/api/notifications', role: Role.patient) as Json,
  );

  Future<void> notificationsLues() =>
      _requete('POST', '/api/notifications/lues', role: Role.patient);

  // ------------------------------------------------------------ pharmacien

  Future<InfoOrdre> verifierOrdre(String numero) async => InfoOrdre.fromJson(
    await _requete(
          'POST',
          '/api/pharmaciens/verifier-ordre',
          corps: {'numero_ordre': numero},
        )
        as Json,
  );

  Future<Officine> inscrire(
    String numero,
    String telephone,
    String code,
  ) async {
    final data =
        await _requete(
              'POST',
              '/api/pharmaciens/inscription',
              corps: {
                'numero_ordre': numero,
                'telephone': telephone,
                'code': code,
              },
            )
            as Json;
    session.connecterPharmacien(data['jeton'] as String);
    return Officine.fromJson(data);
  }

  Future<Officine> officine() async => Officine.fromJson(
    await _requete('GET', '/api/pharmacien/moi', role: Role.pharmacien) as Json,
  );

  Future<Officine> pause(bool enPause) async => Officine.fromJson(
    await _requete(
          'PUT',
          '/api/pharmacien/pause',
          role: Role.pharmacien,
          corps: {'en_pause': enPause},
        )
        as Json,
  );

  Future<Officine> modifierOfficine({
    String? ouverture,
    String? fermeture,
    List<String>? gardes,
  }) async => Officine.fromJson(
    await _requete(
          'PUT',
          '/api/pharmacien/profil',
          role: Role.pharmacien,
          corps: {
            'ouverture': ?ouverture,
            'fermeture': ?fermeture,
            'gardes': ?gardes,
          },
        )
        as Json,
  );

  Future<List<String>> logiciels() async {
    final data = await _requete('GET', '/api/pharmacien/logiciels') as List;
    return [for (final l in data) l as String];
  }

  Future<Officine> brancherLogiciel(String nom, String cle) async =>
      Officine.fromJson(
        await _requete(
              'POST',
              '/api/pharmacien/logiciel',
              role: Role.pharmacien,
              corps: {'nom': nom, 'cle': cle},
            )
            as Json,
      );

  Future<Officine> synchroniser() async => Officine.fromJson(
    await _requete(
          'POST',
          '/api/pharmacien/synchroniser',
          role: Role.pharmacien,
        )
        as Json,
  );

  Future<ReservationsOfficine> reservationsOfficine() async =>
      ReservationsOfficine.fromJson(
        await _requete(
              'GET',
              '/api/pharmacien/reservations',
              role: Role.pharmacien,
            )
            as Json,
      );

  Future<void> confirmer(String id) => _requete(
    'POST',
    '/api/pharmacien/reservations/$id/confirmer',
    role: Role.pharmacien,
  );

  Future<void> refuser(String id, String motif) => _requete(
    'POST',
    '/api/pharmacien/reservations/$id/refuser',
    role: Role.pharmacien,
    corps: {'motif': motif},
  );

  Future<Reservation> lireQr(String contenu) async => Reservation.fromJson(
    await _requete(
          'POST',
          '/api/pharmacien/qr',
          role: Role.pharmacien,
          corps: {'contenu': contenu},
        )
        as Json,
  );

  Future<Reservation> remettre(String id) async => Reservation.fromJson(
    await _requete(
          'POST',
          '/api/pharmacien/reservations/$id/remettre',
          role: Role.pharmacien,
        )
        as Json,
  );

  // ------------------------------------------------------------ démonstration

  Future<List<Json>> comptesDemo() async {
    final data = await _requete('GET', '/api/demo/pharmaciens') as List;
    return [for (final c in data) c as Json];
  }

  Future<List<Json>> numerosInscriptionDemo() async {
    final data = await _requete('GET', '/api/demo/inscription') as List;
    return [for (final c in data) c as Json];
  }

  // ------------------------------------------------------------ interne

  Future<dynamic> _requete(
    String methode,
    String chemin, {
    Map<String, String>? query,
    Object? corps,
    Role? role,
  }) async {
    final uri = Uri.parse('$_base$chemin').replace(queryParameters: query);
    final requete = http.Request(methode, uri);
    if (corps != null) {
      requete.headers['Content-Type'] = 'application/json';
      requete.body = jsonEncode(corps);
    }
    _authentifier(requete, role);
    return _envoyer(requete, role: role);
  }

  void _authentifier(http.BaseRequest requete, Role? role) {
    final jeton = switch (role) {
      Role.patient => session.jetonPatient,
      Role.pharmacien => session.jetonPharmacien,
      null => null,
    };
    if (jeton != null) requete.headers['Authorization'] = 'Bearer $jeton';
  }

  Future<dynamic> _envoyer(
    http.BaseRequest requete, {
    Role? role,
    Duration delai = _delai,
  }) async {
    final http.Response reponse;
    try {
      reponse = await http.Response.fromStream(
        await _client.send(requete).timeout(delai),
      );
    } on TimeoutException {
      throw ApiException(tr('Le serveur RX Care ne répond pas. Réessayez.'));
    } catch (_) {
      throw ApiException(
        tr(
          'Impossible de joindre le serveur RX Care. Vérifiez votre connexion.',
        ),
      );
    }

    final texte = utf8.decode(reponse.bodyBytes);
    final data = texte.isEmpty ? null : jsonDecode(texte);
    if (reponse.statusCode == 401) {
      // Session expirée : on oublie le jeton pour redemander la connexion
      if (role == Role.patient) session.deconnecterPatient();
      if (role == Role.pharmacien) session.deconnecterPharmacien();
    }
    if (reponse.statusCode >= 400) {
      final detail = data is Map ? data['detail'] : null;
      throw ApiException(
        detail is String
            ? tr(detail)
            : trf('Erreur {n}', {'n': reponse.statusCode}),
        statusCode: reponse.statusCode,
      );
    }
    return data;
  }
}

/// Instance partagée par toute l'application.
final api = Api();
