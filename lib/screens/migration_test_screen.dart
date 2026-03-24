import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/database_migration_helper.dart';
import '../data/migration_logger.dart';
import '../models/preference_model.dart';
import '../models/user_model.dart';
import '../repository/user_repository.dart';
import '../widgets/info_card.dart';
import 'user_form_screen.dart';

class MigrationTestScreen extends StatefulWidget {
  const MigrationTestScreen({super.key});

  @override
  State<MigrationTestScreen> createState() => _MigrationTestScreenState();
}

class _MigrationTestScreenState extends State<MigrationTestScreen> {
  final _dbHelper = DatabaseMigrationHelper.instance;
  late final UserRepository _repository;
  final _searchController = TextEditingController();

  int? _currentVersion;
  String _schema = '';
  List<Map<String, dynamic>> _usersTableInfo = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _indexes = <Map<String, dynamic>>[];
  List<UserModel> _users = <UserModel>[];
  Map<int, PreferenceModel?> _preferences = <int, PreferenceModel?>{};
  Map<String, dynamic> _integrity = <String, dynamic>{};
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _repository = UserRepository(_dbHelper);
    _initialize();
  }

  Future<void> _initialize() async {
    if (!kIsWeb) {
      await _dbHelper.createSampleDataIfEmpty();
    }
    await _loadDatabaseInfo();
  }

  Future<void> _loadDatabaseInfo() async {
    setState(() => _isLoading = true);
    try {
      if (kIsWeb) {
        // На веб sqflite не поддерживается, показываем заглушку
        setState(() {
          _currentVersion = 4;
          _schema = 'SQLite is not supported on Web platform.\n\nUse this app on Android/iOS or modify it to use IndexedDB/localStorage.';
          _usersTableInfo = [];
          _indexes = [];
          _users = [];
          _preferences = {};
          _integrity = {'isValid': false, 'usersCount': 0, 'preferencesCount': 0};
          _isLoading = false;
        });
        return;
      }
      
      final version = await _dbHelper.getDatabaseVersion();
      final schema = await _dbHelper.exportSchema();
      final tableInfo = await _dbHelper.getTableInfo('users');
      final indexes = await _dbHelper.getIndexList('users');
      final users = await _repository.getUsers(search: _searchController.text);
      final integrity = await _repository.validateIntegrity();

      final prefs = <int, PreferenceModel?>{};
      for (final user in users) {
        if (user.id != null) {
          prefs[user.id!] = await _repository.getPreferenceForUser(user.id!);
        }
      }

      if (!mounted) return;
      setState(() {
        _currentVersion = version;
        _schema = schema;
        _usersTableInfo = tableInfo;
        _indexes = indexes;
        _users = users;
        _preferences = prefs;
        _integrity = integrity;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _runMigrationTest() async {
    try {
      await _dbHelper.testMigration();
      await _loadDatabaseInfo();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Migration test passed!')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Migration test failed: $e')),
      );
    }
  }

  Future<void> _simulateMigration(int fromVersion) async {
    try {
      setState(() => _isLoading = true);
      await _dbHelper.seedOldVersionAndUpgrade(fromVersion);
      await _loadDatabaseInfo();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Migration from v$fromVersion to v${DatabaseMigrationHelper.currentVersion} completed')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Simulation failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _openUserForm([UserModel? user]) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => UserFormScreen(repository: _repository, user: user),
      ),
    );
    if (changed == true) {
      await _loadDatabaseInfo();
    }
  }

  Future<void> _deleteUser(UserModel user) async {
    if (user.id == null) return;
    await _repository.deleteUser(user.id!);
    await _loadDatabaseInfo();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Widget _buildUsersSection() {
    final isMobile = MediaQuery.of(context).size.width < 600;
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Users + Preferences', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        TextField(
          controller: _searchController,
          decoration: InputDecoration(
            hintText: 'Search by name, email, phone',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: IconButton(
              onPressed: _loadDatabaseInfo,
              icon: const Icon(Icons.close),
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onSubmitted: (_) => _loadDatabaseInfo(),
        ),
        const SizedBox(height: 12),
        if (_users.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Column(
                children: [
                  Icon(Icons.people_outline, size: 48, color: Colors.grey[400]),
                  const SizedBox(height: 8),
                  Text('No users found', style: TextStyle(color: Colors.grey[600])),
                ],
              ),
            ),
          )
        else
          ..._users.map((user) {
            final preference = user.id == null ? null : _preferences[user.id!];
            return Card(
              elevation: 1,
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.indigo.shade100,
                          ),
                          child: Icon(Icons.person, color: Colors.indigo.shade600),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                user.name,
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                              ),
                              Text(
                                user.email,
                                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                              ),
                            ],
                          ),
                        ),
                        if (!isMobile)
                          Row(
                            spacing: 8,
                            children: [
                              Tooltip(
                                message: 'Edit user',
                                child: IconButton(
                                  onPressed: () => _openUserForm(user),
                                  icon: const Icon(Icons.edit),
                                  iconSize: 20,
                                ),
                              ),
                              Tooltip(
                                message: 'Delete user',
                                child: IconButton(
                                  onPressed: () => _deleteUser(user),
                                  icon: const Icon(Icons.delete),
                                  iconSize: 20,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      children: [
                        Chip(
                          avatar: const Icon(Icons.phone, size: 16),
                          label: Text(user.phone ?? 'N/A'),
                        ),
                        Chip(
                          avatar: const Icon(Icons.palette, size: 16),
                          label: Text(preference?.theme ?? '-'),
                        ),
                        Chip(
                          avatar: const Icon(Icons.language, size: 16),
                          label: Text(preference?.language ?? '-'),
                        ),
                      ],
                    ),
                    if (isMobile)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton.icon(
                              onPressed: () => _openUserForm(user),
                              icon: const Icon(Icons.edit),
                              label: const Text('Edit'),
                            ),
                            TextButton.icon(
                              onPressed: () => _deleteUser(user),
                              icon: const Icon(Icons.delete),
                              label: const Text('Delete'),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildColumnsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Users Table Structure', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        if (_usersTableInfo.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: Text('No columns found', style: TextStyle(color: Colors.grey[600])),
            ),
          )
        else
          ..._usersTableInfo.map(
            (col) => Card(
              elevation: 1,
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.blue.shade100,
                      ),
                      child: Icon(Icons.list, color: Colors.blue.shade600, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${col['name'] ?? ''}',
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                          ),
                          Text(
                            '${col['type'] ?? ''} ${col['notnull'] == 1 ? '• NOT NULL' : ''}',
                            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildIndexesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Indexes', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        if (_indexes.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: Text('No indexes found', style: TextStyle(color: Colors.grey[600])),
            ),
          )
        else
          ..._indexes.map(
            (idx) => Card(
              elevation: 1,
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.orange.shade100,
                      ),
                      child: Icon(Icons.speed, color: Colors.orange.shade600, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${idx['name'] ?? ''}',
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                          ),
                          Text(
                            'Unique: ${idx['unique'] == 1 ? "Yes" : "No"}',
                            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildLogsSection() {
    final logs = MigrationLogger.instance.logs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Migration Logs', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            if (logs.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () {
                  MigrationLogger.instance.clear();
                  setState(() {});
                },
                tooltip: 'Clear logs',
              ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxHeight: 300),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.grey[800],
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey[700]!),
          ),
          child: SingleChildScrollView(
            child: SelectableText(
              logs.isEmpty ? 'No logs yet. Run a migration test to see logs.' : logs.join('\n'),
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                color: Colors.white70,
                height: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 600;
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('SQLite Migration Test'),
        elevation: 2,
        centerTitle: !isMobile,
      ),
      floatingActionButton: !isMobile
          ? null
          : FloatingActionButton(
              onPressed: () => _openUserForm(),
              child: const Icon(Icons.add),
            ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadDatabaseInfo,
              child: SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.all(isMobile ? 12 : 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header Section
                      if (!isMobile)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 20),
                          child: Row(
                            children: [
                              Expanded(
                                child: InfoCard(
                                  title: 'Database Version',
                                  subtitle: 'v$_currentVersion',
                                icon: Icons.storage,
                                  color: Colors.indigo,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: InfoCard(
                                  title: 'Integrity Status',
                                  subtitle:
                                      '${_integrity['isValid'] ?? false ? "Valid" : "Invalid"} • ${_integrity['usersCount'] ?? 0} users',
                                  icon: Icons.verified_user,
                                  color: Colors.green,
                                ),
                              ),
                            ],
                          ),
                        )
                      else ...[
                        InfoCard(
                          title: 'Database Version',
                          subtitle: 'Current: $_currentVersion',
                          icon: Icons.storage,
                          color: Colors.indigo,
                        ),
                        const SizedBox(height: 8),
                        InfoCard(
                          title: 'Integrity Check',
                          subtitle:
                              'valid: ${_integrity['isValid'] ?? false}, users: ${_integrity['usersCount'] ?? 0}',
                          icon: Icons.verified_user,
                          color: Colors.green,
                        ),
                        const SizedBox(height: 12),
                      ],
                      // Action Buttons
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ElevatedButton.icon(
                              onPressed: _runMigrationTest,
                              icon: const Icon(Icons.play_arrow),
                              label: const Text('Run Test'),
                              style: ElevatedButton.styleFrom(
                                padding: EdgeInsets.symmetric(
                                  horizontal: isMobile ? 12 : 16,
                                  vertical: isMobile ? 8 : 12,
                                ),
                              ),
                            ),
                            ElevatedButton.icon(
                              onPressed: _loadDatabaseInfo,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Reload'),
                              style: ElevatedButton.styleFrom(
                                padding: EdgeInsets.symmetric(
                                  horizontal: isMobile ? 12 : 16,
                                  vertical: isMobile ? 8 : 12,
                                ),
                              ),
                            ),
                            if (!isMobile)
                              ElevatedButton.icon(
                                onPressed: () => _openUserForm(),
                                icon: const Icon(Icons.person_add),
                                label: const Text('Add User'),
                                style: ElevatedButton.styleFrom(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 12,
                                  ),
                                ),
                              ),
                            PopupMenuButton<int>(
                              onSelected: _simulateMigration,
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 1, child: Text('Simulate v1→v${DatabaseMigrationHelper.currentVersion}')),
                                PopupMenuItem(value: 2, child: Text('Simulate v2→v${DatabaseMigrationHelper.currentVersion}')),
                                PopupMenuItem(value: 3, child: Text('Simulate v3→v${DatabaseMigrationHelper.currentVersion}')),
                              ],
                              child: Chip(
                                avatar: const Icon(Icons.upgrade),
                                label: const Text('Migration'),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      // Users Section
                      _buildUsersSection(),
                      const SizedBox(height: 24),
                      // Database Structure
                      if (!isMobile)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: _buildColumnsSection()),
                            const SizedBox(width: 16),
                            Expanded(child: _buildIndexesSection()),
                          ],
                        )
                      else ...[
                        _buildColumnsSection(),
                        const SizedBox(height: 24),
                        _buildIndexesSection(),
                      ],
                      const SizedBox(height: 24),
                      // Schema Section
                      const Text('Database Schema', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.grey[800],
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.grey[700]!),
                        ),
                        child: SelectableText(
                          _schema,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      // Logs Section
                      _buildLogsSection(),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
