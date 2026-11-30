import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Un proche pour qui on cherche : « Moi », « Papa · Ariana », « Enfants »…
/// Les profils restent sur le téléphone : le serveur ne reçoit que l'identifiant et le prénom.
class Profil {
  Profil({
    required this.id,
    required this.nom,
    required this.relation,
    this.gouvernorat,
    this.gouvernoratNom,
    this.delegation,
    this.delegationNom,
  });

  final String id;
  String nom;
  String relation; // moi, parent, enfant, conjoint, autre
  String? gouvernorat;
  String? gouvernoratNom;
  String? delegation;
  String? delegationNom;

  bool get aUneZone => delegation != null;
  String get zone =>
      delegationNom == null ? '' : '$delegationNom, $gouvernoratNom';

  Map<String, Object?> toJson() => {
    'id': id,
    'nom': nom,
    'relation': relation,
    'gouvernorat': gouvernorat,
    'gouvernorat_nom': gouvernoratNom,
    'delegation': delegation,
    'delegation_nom': delegationNom,
  };

  factory Profil.fromJson(Map<String, dynamic> j) => Profil(
    id: j['id'] as String,
    nom: j['nom'] as String,
    relation: j['relation'] as String? ?? 'autre',
    gouvernorat: j['gouvernorat'] as String?,
    gouvernoratNom: j['gouvernorat_nom'] as String?,
    delegation: j['delegation'] as String?,
    delegationNom: j['delegation_nom'] as String?,
  );

  static String nouvelId() =>
      'p${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${Random().nextInt(1 << 20).toRadixString(36)}';
}

/// État de l'application gardé sur le téléphone : langue, connexions, profils.
class Session extends ChangeNotifier {
  SharedPreferences? _prefs;

  String langue = 'fr';
  bool langueChoisie = false;
  String? jetonPatient;
  String? telephonePatient;
  String? prenomPatient;

  /// Identifiant secret et aléatoire de ce téléphone : il permet de suivre un médicament
  /// sans compte (il tiendra lieu de jeton FCM quand les notifications push seront branchées).
  String jetonAppareil = _nouveauJeton();

  static String _nouveauJeton() {
    final alea = Random.secure();
    return base64UrlEncode(
      List<int>.generate(32, (_) => alea.nextInt(256)),
    ).replaceAll('=', '');
  }

  String? jetonPharmacien;
  List<Profil> profils = [];
  String? profilActifId;

  Profil get profilActif => profils.firstWhere(
    (p) => p.id == profilActifId,
    orElse: () => profils.first,
  );

  bool get patientConnecte => jetonPatient != null;
  bool get pharmacienConnecte => jetonPharmacien != null;

  Future<void> charger() async {
    try {
      _prefs = await SharedPreferences.getInstance();
    } catch (_) {
      _prefs = null; // stockage indisponible : l'application marche quand même
    }
    final p = _prefs;
    if (p != null) {
      langue = p.getString('langue') ?? 'fr';
      langueChoisie = p.getBool('langue_choisie') ?? false;
      jetonPatient = p.getString('jeton_patient');
      telephonePatient = p.getString('telephone_patient');
      prenomPatient = p.getString('prenom_patient');
      final appareil = p.getString('jeton_appareil');
      if (appareil != null) {
        jetonAppareil = appareil;
      } else {
        await p.setString('jeton_appareil', jetonAppareil);
      }
      jetonPharmacien = p.getString('jeton_pharmacien');
      profilActifId = p.getString('profil_actif');
      final brut = p.getString('profils');
      if (brut != null) {
        try {
          profils = (jsonDecode(brut) as List)
              .map((e) => Profil.fromJson(e as Map<String, dynamic>))
              .toList();
        } catch (_) {
          profils = [];
        }
      }
    }
    if (profils.isEmpty) {
      profils = [Profil(id: 'moi', nom: 'Moi', relation: 'moi')];
    }
    profilActifId ??= profils.first.id;
  }

  Future<void> _enregistrer() async {
    final p = _prefs;
    if (p == null) return;
    await p.setString('langue', langue);
    await p.setBool('langue_choisie', langueChoisie);
    await p.setString(
      'profils',
      jsonEncode(profils.map((e) => e.toJson()).toList()),
    );
    if (profilActifId != null) {
      await p.setString('profil_actif', profilActifId!);
    }
    Future<void> ecrire(String cle, String? valeur) =>
        valeur == null ? p.remove(cle) : p.setString(cle, valeur);
    await ecrire('jeton_patient', jetonPatient);
    await ecrire('telephone_patient', telephonePatient);
    await ecrire('prenom_patient', prenomPatient);
    await ecrire('jeton_pharmacien', jetonPharmacien);
  }

  void changerLangue(String l) {
    langue = l;
    langueChoisie = true;
    notifyListeners();
    _enregistrer();
  }

  void connecterPatient(String jeton, String telephone, String prenom) {
    jetonPatient = jeton;
    prenomPatient = prenom;
    telephonePatient = telephone;
    notifyListeners();
    _enregistrer();
  }

  void deconnecterPatient() {
    jetonPatient = null;
    telephonePatient = null;
    prenomPatient = null;
    notifyListeners();
    _enregistrer();
  }

  void connecterPharmacien(String jeton) {
    jetonPharmacien = jeton;
    notifyListeners();
    _enregistrer();
  }

  void deconnecterPharmacien() {
    jetonPharmacien = null;
    notifyListeners();
    _enregistrer();
  }

  void choisirProfil(String id) {
    profilActifId = id;
    notifyListeners();
    _enregistrer();
  }

  void enregistrerProfil(Profil profil) {
    final i = profils.indexWhere((p) => p.id == profil.id);
    if (i >= 0) {
      profils[i] = profil;
    } else {
      profils.add(profil);
    }
    notifyListeners();
    _enregistrer();
  }

  void supprimerProfil(String id) {
    if (profils.length <= 1) return;
    profils.removeWhere((p) => p.id == id);
    if (profilActifId == id) profilActifId = profils.first.id;
    notifyListeners();
    _enregistrer();
  }

  @visibleForTesting
  void reinitialiserPourTests() {
    langue = 'fr';
    profils = [Profil(id: 'moi', nom: 'Moi', relation: 'moi')];
    profilActifId = 'moi';
  }
}

final session = Session();
