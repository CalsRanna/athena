import 'package:athena_ui/athena_ui.dart';
import 'package:flutter/material.dart';

void main() {
  runApp(const AthenaApp());
}

class AthenaApp extends StatelessWidget {
  const AthenaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Athena',
      theme: ThemeData.dark(useMaterial3: true),
      home: const AthenaPlaceholderPage(),
    );
  }
}
