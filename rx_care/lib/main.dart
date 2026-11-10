import 'package:flutter/material.dart';

import 'screens/accueil_screen.dart';
import 'theme.dart';

void main() {
  runApp(const RxCareApp());
}

class RxCareApp extends StatelessWidget {
  const RxCareApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RX Care',
      debugShowCheckedModeBanner: false,
      theme: themeRxCare(),
      home: const AccueilScreen(),
    );
  }
}
