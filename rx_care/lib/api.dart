import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';
import 'models.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Client de l'API RX Care (FastAPI).
class Api {
  Api({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _base = baseUrl ?? apiUrl;

  final http.Client _client;
  final String _base;

  static const _delai = Duration(seconds: 8);

  // ------------------------------------------------------------ catalogue

  Future<List<Gouvernorat>> zones() async {
    final data = await _requete('GET', '/api/zones') as List;
    return data.map((g) => Gouvernorat.fromJson(g as Json)).toList();
  }

  Future<List<Medicament>> medicaments(String recherche) async {
    final data =
        await _requete('GET', '/api/medicaments', query: {'q': recherche})
            as List;
    return data.map((m) => Medicament.fromJson(m as Json)).toList();
  }

  Future<List<Pharmacie>> pharmacies(String delegation) async {
    final data =
        await _requete(
              'GET',
              '/api/pharmacies',
              query: {'delegation': delegation},
            )
            as List;
    return data.map((p) => Pharmacie.fromJson(p as Json)).toList();
  }

  // ------------------------------------------------------------ patient

  Future<Demande> creerDemande(String medicamentId, String delegation) async {
    final data = await _requete(
      'POST',
      '/api/demandes',
      corps: {'medicament_id': medicamentId, 'delegation': delegation},
    );
    return Demande.fromJson(data as Json);
  }

  Future<Demande> demande(String id) async =>
      Demande.fromJson(await _requete('GET', '/api/demandes/$id') as Json);

  Future<Demande> elargir(String id) async => Demande.fromJson(
    await _requete('POST', '/api/demandes/$id/elargir') as Json,
  );

  // ------------------------------------------------------------ pharmacien

  Future<List<DemandeRecue>> demandesRecues(String pharmacieId) async {
    final data =
        await _requete('GET', '/api/pharmacies/$pharmacieId/demandes') as List;
    return data.map((d) => DemandeRecue.fromJson(d as Json)).toList();
  }

  /// [statut] : `disponible`, `partiel` ou `non`.
  Future<void> repondre(
    String pharmacieId,
    String medicamentId,
    String statut,
  ) async {
    await _requete(
      'POST',
      '/api/pharmacies/$pharmacieId/reponses',
      corps: {'medicament_id': medicamentId, 'statut': statut},
    );
  }

  Future<List<MaDisponibilite>> mesDisponibilites(String pharmacieId) async {
    final data =
        await _requete('GET', '/api/pharmacies/$pharmacieId/disponibilites')
            as List;
    return data.map((d) => MaDisponibilite.fromJson(d as Json)).toList();
  }

  /// Publie ou reconfirme une disponibilité (visible 48 h).
  Future<void> publier(
    String pharmacieId,
    String medicamentId,
    String statut,
  ) async {
    await _requete(
      'PUT',
      '/api/pharmacies/$pharmacieId/disponibilites/$medicamentId',
      corps: {'statut': statut},
    );
  }

  Future<void> plusDisponible(String pharmacieId, String medicamentId) async {
    await _requete(
      'DELETE',
      '/api/pharmacies/$pharmacieId/disponibilites/$medicamentId',
    );
  }

  // ------------------------------------------------------------ interne

  Future<dynamic> _requete(
    String methode,
    String chemin, {
    Map<String, String>? query,
    Object? corps,
  }) async {
    final uri = Uri.parse('$_base$chemin').replace(queryParameters: query);
    final http.Response reponse;
    try {
      final requete = http.Request(methode, uri);
      if (corps != null) {
        requete.headers['Content-Type'] = 'application/json';
        requete.body = jsonEncode(corps);
      }
      reponse = await http.Response.fromStream(
        await _client.send(requete).timeout(_delai),
      );
    } on TimeoutException {
      throw ApiException('Le serveur RX Care ne répond pas. Réessayez.');
    } catch (_) {
      throw ApiException(
        'Impossible de joindre le serveur RX Care ($_base). Vérifiez que l\'API est lancée.',
      );
    }

    final texte = utf8.decode(reponse.bodyBytes);
    final data = texte.isEmpty ? null : jsonDecode(texte);
    if (reponse.statusCode >= 400) {
      final detail = data is Map ? data['detail'] : null;
      throw ApiException(
        detail is String ? detail : 'Erreur ${reponse.statusCode}',
        statusCode: reponse.statusCode,
      );
    }
    return data;
  }
}

/// Instance partagée par toute l'application.
final api = Api();
