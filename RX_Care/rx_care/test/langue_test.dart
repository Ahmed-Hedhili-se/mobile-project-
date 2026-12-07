import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rx_care/api.dart';
import 'package:rx_care/langue.dart';
import 'package:rx_care/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Premier argument littéral de chaque appel tr(...) dans lib/.
Iterable<String> clesDuCode() sync* {
  final appel = RegExp(r'''\btr\(\s*('(?:[^'\\\n]|\\.)*'|"(?:[^"\\\n]|\\.)*")''');
  for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
    for (final m in appel.allMatches(f.readAsStringSync())) {
      final brut = m.group(1)!;
      yield brut
          .substring(1, brut.length - 1)
          .replaceAll(r"\'", "'")
          .replaceAll(r'\"', '"')
          .replaceAll(r'\n', '\n')
          .replaceAll(r'\$', r'$');
    }
  }
}

Set<String> champs(String texte) => {for (final m in RegExp(r'\{(\w+)\}').allMatches(texte)) m.group(1)!};

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await api.initialiser();
  });

  test('Chaque texte de l\'interface a sa traduction en derja, avec les mêmes valeurs', () {
    final cles = clesDuCode().toSet();
    expect(cles.length, greaterThan(250));
    expect(cles.where((c) => !derja.containsKey(c)), isEmpty, reason: 'traductions manquantes');
    for (final c in cles) {
      expect(champs(derja[c]!), champs(c), reason: c);
    }
  });

  test('tr() remplace les valeurs dans la langue choisie', () async {
    expect(tr('Bonjour {prenom}', {'prenom': 'Amel'}), 'Bonjour Amel');
    await api.prefs.setString('langue', 'aeb');
    expect(tr('Bonjour {prenom}', {'prenom': 'Amel'}), 'عسلامة Amel');
    expect(tr('Texte sans traduction'), 'Texte sans traduction');
  });

  testWidgets('En derja, l\'accueil est en arabe et se lit de droite à gauche', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await api.prefs.setString('langue', 'aeb');
    await tester.pumpWidget(const RxCareApp());
    await tester.pumpAndSettle();
    expect(find.text('أنا مريض'), findsOneWidget);
    expect(find.text('Je suis patient'), findsNothing);
    expect(Directionality.of(tester.element(find.text('أنا مريض'))), TextDirection.rtl);
  });
}
