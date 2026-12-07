// Régénère les icônes de l'application à partir du logo (PeintreMarque).
// Lancer depuis rx_care : flutter test tool/icone.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rx_care/widgets/design.dart';

Future<void> _png(String chemin, int taille, PeintreMarque peintre) async {
  final enregistreur = ui.PictureRecorder();
  peintre.paint(Canvas(enregistreur), Size.square(taille.toDouble()));
  final image = await enregistreur.endRecording().toImage(taille, taille);
  final octets = await image.toByteData(format: ui.ImageByteFormat.png);
  File(chemin)
    ..createSync(recursive: true)
    ..writeAsBytesSync(octets!.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('icônes Android et iOS', () async {
    const res = 'android/app/src/main/res';
    const densites = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0};
    for (final d in densites.entries) {
      // Android 7 et moins : icône complète, 48 dp
      await _png('$res/mipmap-${d.key}/ic_launcher.png', (48 * d.value).round(), const PeintreMarque());
      // Android 8+ : avant-plan d'icône adaptative, 108 dp (le fond est un dégradé XML)
      await _png('$res/mipmap-${d.key}/ic_launcher_foreground.png', (108 * d.value).round(),
          const PeintreMarque(fond: false, echelle: 1));
    }
    File('$res/drawable/ic_launcher_background.xml').writeAsStringSync('''<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android">
    <gradient android:angle="315" android:startColor="#FF2DD4BF" android:endColor="#FF0E7490" />
</shape>
''');
    File('$res/mipmap-anydpi-v26/ic_launcher.xml')
      ..createSync(recursive: true)
      ..writeAsStringSync('''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@mipmap/ic_launcher_foreground" />
</adaptive-icon>
''');

    // iOS : carré plein, le système arrondit les coins. Taille lue dans le nom (Icon-App-20x20@3x.png).
    final dossier = Directory('ios/Runner/Assets.xcassets/AppIcon.appiconset');
    final nom = RegExp(r'Icon-App-([\d.]+)x[\d.]+@(\d)x\.png$');
    for (final f in dossier.listSync().whereType<File>()) {
      final m = nom.firstMatch(f.path);
      if (m == null) continue;
      final taille = (double.parse(m.group(1)!) * int.parse(m.group(2)!)).round();
      await _png(f.path, taille, const PeintreMarque(arrondi: 0));
    }
  });
}
