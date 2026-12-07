/// E4 · Scanner l'ordonnance : appareil photo intégré, galerie ou saisie manuelle.
library;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../api.dart';
import '../commun.dart';
import '../widgets/design.dart';
import 'accueil.dart';
import '../langue.dart';

/// Se ferme avec `true` si le patient préfère saisir les médicaments.
class ScannerOrdonnance extends StatefulWidget {
  const ScannerOrdonnance({super.key});

  @override
  State<ScannerOrdonnance> createState() => _ScannerOrdonnanceState();
}

class _ScannerOrdonnanceState extends State<ScannerOrdonnance> with WidgetsBindingObserver {
  CameraController? _camera;
  String? _erreur;
  bool _flash = false;
  bool _occupe = false;
  int _ouverture = 0;
  bool _demarrage = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _demarrer();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ouverture++;
    _liberer(_camera);
    super.dispose();
  }

  /// Le greffon peut lever une erreur en libérant une caméra mal initialisée.
  static Future<void> _liberer(CameraController? camera) async {
    try {
      await camera?.dispose();
    } catch (_) {}
  }

  // la caméra est rendue au système quand l'application passe en arrière-plan
  @override
  void didChangeAppLifecycleState(AppLifecycleState etat) {
    if (etat == AppLifecycleState.paused) {
      _ouverture++;
      _liberer(_camera);
      if (mounted) setState(() => _camera = null);
    } else if (etat == AppLifecycleState.resumed && _camera == null) {
      _demarrer();
    }
  }

  Future<void> _demarrer() async {
    if (_demarrage) return; // une seule ouverture à la fois (la demande d'autorisation relance le cycle de vie)
    _demarrage = true;
    final numero = ++_ouverture;
    CameraController? camera;
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw StateError('aucune caméra');
      final dos = cameras.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cameras.first);
      camera = CameraController(dos, ResolutionPreset.high, enableAudio: false);
      await camera.initialize();
      await camera.setFlashMode(FlashMode.off).catchError((_) {});
      if (!mounted || numero != _ouverture) {
        await _liberer(camera);
        return;
      }
      setState(() {
        _camera = camera;
        _erreur = null;
        _flash = false;
      });
    } catch (_) {
      await _liberer(camera);
      if (mounted && numero == _ouverture) {
        setState(() => _erreur = tr('Caméra indisponible. Choisissez une photo dans la galerie.'));
      }
    } finally {
      _demarrage = false;
      // mise en arrière-plan puis retour pendant l'ouverture : recommencer
      if (mounted && numero != _ouverture && WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _demarrer();
      }
    }
  }

  Future<void> _analyser(Future<XFile?> Function() obtenir) async {
    if (_occupe) return;
    setState(() => _occupe = true);
    try {
      final XFile? photo;
      try {
        photo = await obtenir();
      } catch (_) {
        throw ApiErreur(tr('Impossible d\'obtenir la photo'));
      }
      if (photo == null) return;
      final reponse = await api.envoyerPhoto('/ordonnances/analyse', await photo.readAsBytes());
      if (!mounted) return;
      final lues = [for (final l in reponse['lignes']) LigneDemande.depuisAnalyse(l)];
      await Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => VerifierOrdonnance(lues)));
    } on ApiErreur catch (e) {
      if (mounted) message(context, e.message);
    } finally {
      if (mounted) setState(() => _occupe = false);
    }
  }

  Future<void> _basculerFlash() async {
    try {
      await _camera!.setFlashMode(_flash ? FlashMode.off : FlashMode.torch);
      if (mounted) setState(() => _flash = !_flash);
    } catch (_) {
      if (mounted) message(context, tr('Flash indisponible'));
    }
  }

  Widget _bouton(IconData icone, String libelle, VoidCallback? action) => Column(mainAxisSize: MainAxisSize.min, children: [
        IconButton.filledTonal(
          tooltip: libelle,
          style: IconButton.styleFrom(
              backgroundColor: Colors.white24, foregroundColor: Colors.white, fixedSize: const Size(56, 56)),
          onPressed: action,
          icon: Icon(icone),
        ),
        Text(libelle, style: const TextStyle(color: Colors.white, fontSize: 12)),
      ]);

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    return Scaffold(
      backgroundColor: const Color(0xFF241D19),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        leading: const CloseButton(),
        title: Text(tr('Scanner l\'ordonnance'), style: TextStyle(color: Colors.white)),
        centerTitle: true,
        actions: [
          IconButton(
              tooltip: tr('Flash'),
              onPressed: camera == null ? null : _basculerFlash,
              icon: Icon(_flash ? Icons.flash_on : Icons.flash_off)),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(children: [
            const Etapes(1, surFondSombre: true),
            // développement seulement : sauter l'appareil photo (la lecture d'ordonnance est simulée côté serveur)
            if (kDebugMode)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: menthe,
                    minimumSize: const Size.fromHeight(44),
                    side: BorderSide(color: menthe.withValues(alpha: 0.5)),
                  ),
                  onPressed: _occupe
                      ? null
                      : () => _analyser(() async =>
                          XFile.fromData(Uint8List.fromList(const [0xFF, 0xD8, 0xFF, 0xD9]), name: 'test.jpg')),
                  icon: const Icon(Icons.science_outlined, size: 20),
                  label: Text(tr('Ordonnance de test (sans photo)')),
                ),
              ),
            Expanded(
              child: CustomPaint(
                foregroundPainter: _Coins(),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Center(
                    child: camera != null
                        ? CameraPreview(camera)
                        : _erreur != null
                            ? Text(_erreur!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white))
                            : const CircularProgressIndicator(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _occupe ? tr('Analyse en cours…') : tr('Placez toute l\'ordonnance dans le cadre,\nà plat et bien éclairée.'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 16),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              _bouton(Icons.image_outlined, tr('Galerie'),
                  _occupe ? null : () => _analyser(() => ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 80))),
              Semantics(
                button: true,
                label: tr('Prendre la photo'),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: camera == null || _occupe ? null : () => _analyser(camera.takePicture),
                  child: Container(
                    width: 78,
                    height: 78,
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
                    child: Container(
                      decoration: BoxDecoration(shape: BoxShape.circle, color: camera == null ? Colors.white38 : Colors.white),
                      child: _occupe ? const CircularProgressIndicator() : null,
                    ),
                  ),
                ),
              ),
              _bouton(Icons.keyboard_outlined, tr('Saisie'), () => Navigator.pop(context, true)),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _Coins extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = const Color(0xFF2DD4BF)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    const l = 40.0;
    for (final (x, dx) in [(0.0, l), (s.width, -l)]) {
      for (final (y, dy) in [(0.0, l), (s.height, -l)]) {
        canvas.drawLine(Offset(x, y), Offset(x + dx, y), p);
        canvas.drawLine(Offset(x, y), Offset(x, y + dy), p);
      }
    }
  }

  @override
  bool shouldRepaint(_Coins ancien) => false;
}
