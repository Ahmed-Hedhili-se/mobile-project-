import 'package:flutter/material.dart';

import 'i18n.dart';
import 'screens/accueil_screen.dart';
import 'session.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await session.charger();
  runApp(const RxCareApp());
}

class RxCareApp extends StatelessWidget {
  const RxCareApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Toute l'application se redessine quand la langue change (et passe de droite à gauche en arabe)
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => MaterialApp(
        // Nouvelle clé à chaque changement de langue : tous les écrans se redessinent
        key: ValueKey(session.langue),
        title: 'RX Care',
        debugShowCheckedModeBanner: false,
        theme: themeRxCare(),
        builder: (context, child) => Directionality(
          textDirection: enArabe ? TextDirection.rtl : TextDirection.ltr,
          child: child!,
        ),
        home: const AccueilScreen(),
      ),
    );
  }
}
