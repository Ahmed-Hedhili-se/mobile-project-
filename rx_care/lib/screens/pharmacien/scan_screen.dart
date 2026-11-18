import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../api.dart';
import '../../i18n.dart';
import '../../models.dart';
import '../../theme.dart';
import '../../widgets/communs.dart';

/// Au comptoir : scanner le QR du patient (ou taper le code), vérifier, remettre.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _controleur = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );
  final _code = TextEditingController();
  Reservation? _trouvee;
  String? _erreur;
  bool _enCours = false;
  bool _remise = false;

  @override
  void dispose() {
    _controleur.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _lire(String contenu) async {
    if (_enCours || _trouvee != null) return;
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      final r = await api.lireQr(contenu);
      if (!mounted) return;
      await _controleur.stop();
      setState(() => _trouvee = r);
    } catch (e) {
      if (mounted) setState(() => _erreur = e.toString());
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  Future<void> _remettre() async {
    setState(() => _enCours = true);
    try {
      await api.remettre(_trouvee!.id);
      if (mounted) setState(() => _remise = true);
    } catch (e) {
      if (mounted) setState(() => _erreur = e.toString());
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _trouvee;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              EnTeteEncre(
                children: [
                  TitreEnTete(
                    tr('Remise au comptoir'),
                    sousTitre: tr(
                      'Vérifiez l\'ordonnance, scannez le QR du patient, remettez les boîtes.',
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                child: r == null ? _scanner() : _resultat(r),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _scanner() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: AspectRatio(
            aspectRatio: 1,
            child: Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(
                  controller: _controleur,
                  onDetect: (capture) {
                    final valeur = capture.barcodes.firstOrNull?.rawValue;
                    if (valeur != null) _lire(valeur);
                  },
                  errorBuilder: (context, erreur) => Container(
                    color: encreNuit,
                    padding: const EdgeInsets.all(24),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.no_photography_outlined,
                          color: Colors.white,
                          size: 40,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          tr(
                            'Caméra indisponible ici. Tapez le code affiché sous le QR du patient.',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
                IgnorePointer(
                  child: Center(
                    child: Container(
                      width: 220,
                      height: 220,
                      decoration: BoxDecoration(
                        border: Border.all(color: vertNeon, width: 3),
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          tr('Ou tapez le code'),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            controller: _code,
            textCapitalization: TextCapitalization.characters,
            maxLength: 6,
            style: const TextStyle(
              fontSize: 22,
              letterSpacing: 6,
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
            decoration: const InputDecoration(
              counterText: '',
              hintText: 'ABC123',
            ),
            onSubmitted: _lire,
          ),
        ),
        if (_erreur != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(_erreur!, style: const TextStyle(color: briqueNon)),
          ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _enCours ? null : () => _lire(_code.text),
          child: Text(tr('Vérifier le code')),
        ),
      ],
    );
  }

  Widget _resultat(Reservation r) {
    if (_remise) {
      return Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
        ),
        child: MessageEtat(
          icone: Icons.check_circle_rounded,
          titre: tr('Remis au patient'),
          texte: tr(
            'Réservation clôturée. Pensez à retirer les boîtes de votre logiciel si ce n\'est pas fait.',
          ),
          action: FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(tr('Retour aux réservations')),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: vertCroix, width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.verified_rounded, color: vertCroix),
                  const SizedBox(width: 8),
                  Text(
                    trf('Réservation {c} valide', {'c': r.code ?? ''}),
                    style: const TextStyle(
                      color: vertCroix,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  BoiteMedicament(r.medicament.forme, taille: 56),
                  const SizedBox(width: 14),
                  Expanded(child: NomMedicament(r.medicament, grand: false)),
                  Text(
                    '×${r.quantite}',
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      color: vertCroix,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _Verif(
                tr('Vérifiez l\'ordonnance originale (nom, date, signature).'),
              ),
              if (r.avecOrdonnance)
                _Verif(
                  tr(
                    'Quantité déjà plafonnée à celle de l\'ordonnance scannée.',
                  ),
                ),
              _Verif(tr('Encaissez au comptoir, comme d\'habitude.')),
            ],
          ),
        ),
        if (_erreur != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(_erreur!, style: const TextStyle(color: briqueNon)),
          ),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          onPressed: _enCours ? null : _remettre,
          icon: const Icon(Icons.handshake_outlined),
          label: Text(tr('Remis au patient')),
        ),
        TextButton(
          onPressed: () async {
            setState(() {
              _trouvee = null;
              _code.clear();
            });
            await _controleur.start();
          },
          child: Text(tr('Scanner un autre QR')),
        ),
      ],
    );
  }
}

class _Verif extends StatelessWidget {
  const _Verif(this.texte);

  final String texte;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.check_box_outlined, size: 18, color: encre),
        const SizedBox(width: 8),
        Expanded(child: Text(texte, style: const TextStyle(fontSize: 13.5))),
      ],
    ),
  );
}
