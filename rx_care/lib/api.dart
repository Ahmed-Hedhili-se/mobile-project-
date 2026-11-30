import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'config.dart';
import 'i18n.dart';
import 'models.dart';
import 'session.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.indisponible = false});

  final String message;
  final int? statusCode;

  /// Officine fermée, en pause ou sans assez de stock : proposer d'autres officines.
  final bool indisponible;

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

  Future<RechercheMultiple> rechercherPlusieurs(
    List<String> medicamentIds,
    String delegation, {
    int niveau = 1,
  }) async {
    final uri = Uri.parse('$_base/api/recherche/ordonnance').replace(
      queryParameters: {
        'medicament_id': medicamentIds,
        'delegation': delegation,
        'niveau': '$niveau',
      },
    );
    return RechercheMultiple.fromJson(
      await _envoyer(http.Request('GET', uri)) as Json,
    );
  }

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
              role: Role.patient, // rattachée au compte si on est connecté
              corps: {
                'lignes': [
                  for (final l in lignes)
                    {'medicament_id': l.medicament.id, 'quantite': l.quantite},
                ],
              },
            )
            as Json,
      );

  // ------------------------------------------------------------ comptes

  /// DS1 : envoie le code SMS (refusé si un compte existe déjà).
  Future<CodeEnvoye> demanderCode(String telephone) async {
    final data =
        await _requete(
              'POST',
              '/api/auth/code',
              corps: {'telephone': telephone},
            )
            as Json;
    return CodeEnvoye(
      data['telephone'] as String,
      data['code_demo'] as String?,
    );
  }

  /// DS1 : renvoie la preuve que le numéro est vérifié.
  Future<String> verifierCode(String telephone, String code) async {
    final data =
        await _requete(
              'POST',
              '/api/auth/code/verifier',
              corps: {'telephone': telephone, 'code': code},
            )
            as Json;
    return data['verification'] as String;
  }

  /// DS1 : crée le compte et ouvre la session.
  Future<void> creerCompte({
    required String telephone,
    required String verification,
    required String prenom,
    required String motDePasse,
  }) async => _ouvrirSessionPatient(
    await _requete(
          'POST',
          '/api/auth/inscription',
          corps: {
            'telephone': telephone,
            'verification': verification,
            'prenom': prenom,
            'mot_de_passe': motDePasse,
            'langue': session.langue,
          },
        )
        as Json,
  );

  /// DS2, côté patient.
  Future<void> connecterPatient(String telephone, String motDePasse) async =>
      _ouvrirSessionPatient(
        await _requete(
              'POST',
              '/api/auth/connexion',
              corps: {
                'identifiant': telephone,
                'mot_de_passe': motDePasse,
                'role': 'patient',
              },
            )
            as Json,
      );

  void _ouvrirSessionPatient(Json data) => session.connecterPatient(
    data['jeton'] as String,
    data['telephone'] as String,
    data['prenom'] as String,
  );

  /// DS2, côté pharmacien : l'identifiant est l'e-mail.
  Future<Officine> connecterPharmacien(String email, String motDePasse) async {
    final data =
        await _requete(
              'POST',
              '/api/auth/connexion',
              corps: {
                'identifiant': email,
                'mot_de_passe': motDePasse,
                'role': 'pharmacien',
              },
            )
            as Json;
    session.connecterPharmacien(data['jeton'] as String);
    return Officine.fromJson(data);
  }

  /// Ferme la session sur le serveur, puis l'oublie sur le téléphone.
  Future<void> seDeconnecter(Role role) async {
    try {
      await _requete('POST', '/api/auth/deconnexion', role: role);
    } on ApiException {
      // Hors ligne : la session expirera d'elle-même
    }
    role == Role.patient
        ? session.deconnecterPatient()
        : session.deconnecterPharmacien();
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

  Future<Notifications> notificationsOfficine() async => Notifications.fromJson(
    await _requete(
          'GET',
          '/api/pharmacien/notifications',
          role: Role.pharmacien,
        )
        as Json,
  );

  Future<void> notificationsOfficineLues() => _requete(
    'POST',
    '/api/pharmacien/notifications/lues',
    role: Role.pharmacien,
  );

  // ------------------------------------------------------------ pharmacien

  Future<InfoOrdre> verifierOrdre(String numero) async => InfoOrdre.fromJson(
    await _requete(
          'POST',
          '/api/pharmaciens/verifier-ordre',
          corps: {'numero_ordre': numero},
        )
        as Json,
  );

  /// DS6 : les deux étapes du formulaire sont envoyées ensemble.
  Future<Officine> inscrire({
    required String numeroOrdre,
    required String email,
    required String ouverture,
    required String fermeture,
    required List<String> gardes,
    required String logiciel,
    required String cle,
    required String motDePasse,
  }) async {
    final data =
        await _requete(
              'POST',
              '/api/pharmaciens/inscription',
              corps: {
                'numero_ordre': numeroOrdre,
                'email': email,
                'ouverture': ouverture,
                'fermeture': fermeture,
                'gardes': gardes,
                'logiciel': logiciel,
                'cle': cle,
                'mot_de_passe': motDePasse,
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

  /// DS5 : un QR valide passe directement la réservation à « retirée ».
  Future<Reservation> lireQr(String contenu) async => Reservation.fromJson(
    await _requete(
          'POST',
          '/api/pharmacien/qr',
          role: Role.pharmacien,
          corps: {'contenu': contenu},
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
    requete.headers['X-Appareil'] = session.jetonAppareil;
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
      var detail = data is Map ? data['detail'] : null;
      var indisponible = false;
      if (detail is Map) {
        indisponible = detail['indisponible'] == true;
        detail = detail['message'];
      }
      throw ApiException(
        detail is String
            ? tr(detail)
            : trf('Erreur {n}', {'n': reponse.statusCode}),
        statusCode: reponse.statusCode,
        indisponible: indisponible,
      );
    }
    return data;
  }
}

/// Instance partagée par toute l'application (remplaçable dans les tests).
Api api = Api();
