import 'package:flutter/material.dart';

import '../i18n.dart';
import '../models.dart';
import '../theme.dart';

/// En-tête bleu-pétrole aux coins arrondis en bas, commun à tous les écrans.
class EnTeteEncre extends StatelessWidget {
  const EnTeteEncre({
    super.key,
    required this.children,
    this.retour = true,
    this.action,
  });

  final List<Widget> children;
  final bool retour;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: encre,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 48,
                child: Row(
                  children: [
                    if (retour)
                      IconButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        tooltip: tr('Retour'),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.08),
                        ),
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: Colors.white,
                        ),
                      ),
                    const Spacer(),
                    ?action,
                  ],
                ),
              ),
              const SizedBox(height: 10),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// Grand titre blanc des en-têtes.
class TitreEnTete extends StatelessWidget {
  const TitreEnTete(this.texte, {super.key, this.sousTitre});

  final String texte;
  final String? sousTitre;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          texte,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 28,
            fontWeight: FontWeight.w600,
            height: 1.15,
            letterSpacing: -0.6,
          ),
        ),
        if (sousTitre != null) ...[
          const SizedBox(height: 6),
          Text(
            sousTitre!,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.72),
              fontSize: 15,
              fontWeight: FontWeight.w300,
            ),
          ),
        ],
      ],
    );
  }
}

/// Panneau blanc qui regroupe des lignes séparées par un trait fin.
class Panneau extends StatelessWidget {
  const Panneau({super.key, required this.lignes});

  final List<Widget> lignes;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              for (var i = 0; i < lignes.length; i++) ...[
                if (i > 0) const Divider(indent: 76),
                lignes[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Petite « boîte de médicament » dont l'icône dépend de la forme.
class BoiteMedicament extends StatelessWidget {
  const BoiteMedicament(this.forme, {super.key, this.taille = 48});

  final String forme;
  final double taille;

  static IconData iconePour(String forme) {
    final f = forme.toLowerCase();
    if (f.contains('stylo') || f.contains('seringue')) {
      return Icons.vaccines_outlined;
    }
    if (f.contains('inhal') || f.contains('aérosol')) return Icons.air_rounded;
    if (f.contains('sachet')) return Icons.inventory_2_outlined;
    if (f.contains('buvable') || f.contains('sirop')) {
      return Icons.local_drink_outlined;
    }
    return Icons.medication_outlined;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: taille,
      height: taille,
      decoration: BoxDecoration(
        color: const Color(0xFFE3F3EA),
        borderRadius: BorderRadius.circular(taille * 0.3),
      ),
      child: Icon(iconePour(forme), color: vertCroix, size: taille * 0.5),
    );
  }
}

/// Nom du médicament en gras, dosage et forme en dessous.
class NomMedicament extends StatelessWidget {
  const NomMedicament(
    this.m, {
    super.key,
    this.blanc = false,
    this.grand = false,
  });

  final Medicament m;
  final bool blanc;
  final bool grand;

  @override
  Widget build(BuildContext context) {
    final couleur = blanc ? Colors.white : encre;
    final douce = blanc ? Colors.white.withValues(alpha: 0.72) : texteDoux;
    final details = [
      m.dosage,
      tr(m.forme),
    ].where((t) => t.isNotEmpty).join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          m.nom,
          style: TextStyle(
            color: couleur,
            fontSize: grand ? 28 : 16.5,
            fontWeight: FontWeight.w600,
            height: 1.15,
            letterSpacing: grand ? -0.6 : 0,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          details,
          style: TextStyle(
            color: douce,
            fontSize: grand ? 16 : 13.5,
            fontWeight: FontWeight.w300,
          ),
        ),
      ],
    );
  }
}

/// Pastille de niveau de stock : point lumineux + libellé.
class PastilleStatut extends StatelessWidget {
  const PastilleStatut(this.statut, {super.key});

  /// disponible, peu, rupture, inconnu
  final String statut;

  static (String, Color) libelle(String statut) => switch (statut) {
    'disponible' => (tr('Disponible'), vertCroix),
    'peu' => (tr('Peu de stock'), ambrePartiel),
    'rupture' => (tr('Rupture'), briqueNon),
    _ => (tr('Stock inconnu'), texteDoux),
  };

  @override
  Widget build(BuildContext context) {
    final (texte, couleur) = libelle(statut);
    return Etiquette(texte, couleur: couleur, point: true);
  }
}

/// Petite étiquette arrondie (statut, « De garde », « Fermée »…).
class Etiquette extends StatelessWidget {
  const Etiquette(
    this.texte, {
    super.key,
    required this.couleur,
    this.point = false,
    this.icone,
  });

  final String texte;
  final Color couleur;
  final bool point;
  final IconData? icone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 10, 4),
      decoration: BoxDecoration(
        color: couleur.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (point)
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: couleur,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: couleur.withValues(alpha: 0.5),
                    blurRadius: 6,
                  ),
                ],
              ),
            ),
          if (icone != null) Icon(icone, size: 14, color: couleur),
          if (point || icone != null) const SizedBox(width: 6),
          Flexible(
            child: Text(
              texte,
              style: TextStyle(
                color: couleur,
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Message pour les états vides, d'attente ou d'erreur.
class MessageEtat extends StatelessWidget {
  const MessageEtat({
    super.key,
    required this.icone,
    required this.titre,
    this.texte,
    this.action,
    this.couleur,
  });

  final IconData icone;
  final String titre;
  final String? texte;
  final Widget? action;
  final Color? couleur;

  @override
  Widget build(BuildContext context) {
    final c = couleur ?? vertCroix;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: c.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: Icon(icone, size: 30, color: c),
          ),
          const SizedBox(height: 16),
          Text(
            titre,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: encre,
            ),
          ),
          if (texte != null) ...[
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Text(
                texte!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: texteDoux, height: 1.45),
              ),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 18), action!],
        ],
      ),
    );
  }
}

/// Erreur réseau avec bouton « Réessayer ».
class MessageErreur extends StatelessWidget {
  const MessageErreur(this.erreur, {super.key, required this.reessayer});

  final Object erreur;
  final VoidCallback reessayer;

  @override
  Widget build(BuildContext context) {
    return MessageEtat(
      icone: Icons.wifi_off_rounded,
      couleur: briqueNon,
      titre: tr('Serveur RX Care injoignable'),
      texte: erreur.toString(),
      action: OutlinedButton.icon(
        onPressed: reessayer,
        icon: const Icon(Icons.refresh_rounded),
        label: Text(tr('Réessayer')),
      ),
    );
  }
}

class Chargement extends StatelessWidget {
  const Chargement({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(32),
    child: Center(child: CircularProgressIndicator(strokeWidth: 3)),
  );
}

void afficherMessage(
  BuildContext context,
  String message, {
  bool erreur = false,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: erreur ? briqueNon : null,
      ),
    );
}
