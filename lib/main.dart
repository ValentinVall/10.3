import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'data/database_migration_helper.dart';
import 'screens/migration_test_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Инициализируем БД только на мобильных платформах
  if (!kIsWeb) {
    await DatabaseMigrationHelper.instance.database;
  }
  
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'SQLite Migration Demo',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
        appBarTheme: AppBarTheme(
          elevation: 0,
          backgroundColor: Colors.indigo.shade600,
          foregroundColor: Colors.white,
        ),
      ),
      home: const MigrationTestScreen(),
    );
  }
}
