import 'package:flutter/material.dart';

import 'pages/pairing_page.dart';

/// App shell.
///
/// M0 scope: prove the three platforms render and that pairing reaches a real
/// Host. Navigation and theming are deliberately minimal until the connection
/// path is verified on device.
class HarnessApp extends StatelessWidget {
  const HarnessApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Harness',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4D6BFE),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const PairingPage(),
    );
  }
}
