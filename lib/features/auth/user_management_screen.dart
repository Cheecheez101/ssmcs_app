import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/backend_api_client.dart';
import '../../models/user_model.dart';
import 'auth_provider.dart';

class UserManagementScreen extends ConsumerStatefulWidget {
  const UserManagementScreen({super.key});

  @override
  ConsumerState<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends ConsumerState<UserManagementScreen> {
  List<BackendUser> _users = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchUsers();
  }

  Future<void> _fetchUsers() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final auth = ref.read(authControllerProvider);
      final client = BackendApiClient(
        token: auth.session?.accessToken,
        shopId: auth.session?.shopId,
        role: auth.session?.role.toJson(),
      );
      final users = await client.getUsers();
      if (mounted) {
        setState(() {
          _users = users;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('User Management'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _fetchUsers,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Error: $_error'),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: _fetchUsers,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : _users.isEmpty
                  ? const Center(child: Text('No users found'))
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _users.length,
                      itemBuilder: (context, index) {
                        return _UserCard(
                          user: _users[index],
                          onChanged: _fetchUsers,
                        );
                      },
                    ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddUserDialog(context),
        child: const Icon(Icons.add),
      ),
    );
  }

  Future<void> _showAddUserDialog(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passwordCtrl = TextEditingController();
    AppRole selectedRole = AppRole.cashier;
    bool isShopAdmin = false;

    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Add User'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Name')),
                const SizedBox(height: 10),
                TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Phone')),
                const SizedBox(height: 10),
                TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email')),
                const SizedBox(height: 10),
                TextField(
                  controller: passwordCtrl,
                  decoration: const InputDecoration(labelText: 'Password'),
                  obscureText: true,
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<AppRole>(
                  initialValue: selectedRole,
                  decoration: const InputDecoration(labelText: 'Role'),
                  items: AppRole.values
                      .where((role) => role != AppRole.owner)
                      .map((role) => DropdownMenuItem(
                          value: role, child: Text(role.name.toUpperCase())))
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() {
                        selectedRole = value;
                        if (value == AppRole.manager) isShopAdmin = true;
                      });
                    }
                  },
                ),
                SwitchListTile(
                  value: isShopAdmin,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Shop Admin'),
                  onChanged: (value) => setState(() => isShopAdmin = value),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.isEmpty || phoneCtrl.text.isEmpty || passwordCtrl.text.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Please fill all required fields')));
                  return;
                }
                try {
                  final auth = ref.read(authControllerProvider);
                  final client = BackendApiClient(
                    token: auth.session?.accessToken,
                    shopId: auth.session?.shopId,
                    role: auth.session?.role.toJson(),
                  );
                  await client.createUser({
                    'name': nameCtrl.text.trim(),
                    'phone': phoneCtrl.text.trim(),
                    'email': emailCtrl.text.trim(),
                    'password': passwordCtrl.text.trim(),
                    'role': selectedRole.toJson(),
                    'is_shop_admin': isShopAdmin,
                    'shop_id': auth.session?.shopId,
                  });
                  if (context.mounted) Navigator.pop(context);
                  _fetchUsers();
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error: ${e.toString()}')));
                  }
                }
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }
}

class _UserCard extends ConsumerWidget {
  const _UserCard({required this.user, required this.onChanged});

  final BackendUser user;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: user.isActive ? Colors.green : Colors.grey,
                  child: Text(user.name.isNotEmpty ? user.name[0].toUpperCase() : '?',
                      style: const TextStyle(color: Colors.white)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user.name,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16)),
                      if (user.email.isNotEmpty)
                        Text(user.email,
                            style:
                                TextStyle(color: Colors.grey[600], fontSize: 12)),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (action) => _handleAction(context, ref, action),
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'edit', child: Text('Edit User')),
                    const PopupMenuItem(value: 'logs', child: Text('View Logs')),
                    PopupMenuItem(
                        value: 'toggle',
                        child: Text(user.isActive ? 'Deactivate' : 'Activate')),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete User',
                          style: TextStyle(color: Colors.red)),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Phone: ${user.phone}'),
            Text(
                'Role: ${user.role.name.toUpperCase()}${user.isShopAdmin ? " • ADMIN" : ""}'),
          ],
        ),
      ),
    );
  }

  Future<void> _handleAction(
      BuildContext context, WidgetRef ref, String action) async {
    final auth = ref.read(authControllerProvider);
    final client = BackendApiClient(
      token: auth.session?.accessToken,
      shopId: auth.session?.shopId,
      role: auth.session?.role.toJson(),
    );

    try {
      if (action == 'logs') {
        await _showLogs(context, client);
        return;
      }
      if (action == 'toggle') {
        await client.updateUser(user.userId, {'is_active': !user.isActive});
        onChanged();
        return;
      }
      if (action == 'delete') {
        final confirm = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete user'),
            content: Text('Are you sure you want to delete ${user.name}? This action cannot be undone.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel')),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('Delete'),
              ),
            ],
          ),
        );
        if (confirm == true) {
          await client.deleteUser(user.userId);
          onChanged();
        }
        return;
      }
      if (action == 'edit') {
        await _showEditDialog(context, client);
        onChanged();
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: ${e.toString()}')));
      }
    }
  }

  Future<void> _showEditDialog(
      BuildContext context, BackendApiClient client) async {
    final nameCtrl = TextEditingController(text: user.name);
    final phoneCtrl = TextEditingController(text: user.phone);
    final emailCtrl = TextEditingController(text: user.email);
    final passwordCtrl = TextEditingController();
    AppRole selectedRole = user.role;
    bool isActive = user.isActive;
    bool isShopAdmin = user.isShopAdmin;

    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('Edit ${user.name}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Name')),
                const SizedBox(height: 10),
                TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Phone')),
                const SizedBox(height: 10),
                TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email')),
                const SizedBox(height: 10),
                TextField(
                  controller: passwordCtrl,
                  decoration: const InputDecoration(
                      labelText: 'New Password (optional)'),
                  obscureText: true,
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<AppRole>(
                  initialValue: selectedRole,
                  decoration: const InputDecoration(labelText: 'Role'),
                  items: AppRole.values
                      .where((role) => role != AppRole.owner || role == user.role)
                      .map((role) => DropdownMenuItem(
                          value: role, child: Text(role.name.toUpperCase())))
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() {
                        selectedRole = value;
                        if (value == AppRole.manager) isShopAdmin = true;
                      });
                    }
                  },
                ),
                SwitchListTile(
                  value: isShopAdmin,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Shop Admin'),
                  onChanged: (value) => setState(() => isShopAdmin = value),
                ),
                SwitchListTile(
                  value: isActive,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Active'),
                  onChanged: (value) => setState(() => isActive = value),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final payload = <String, dynamic>{
                  'name': nameCtrl.text.trim(),
                  'phone': phoneCtrl.text.trim(),
                  'email': emailCtrl.text.trim(),
                  'role': selectedRole.toJson(),
                  'is_active': isActive,
                  'is_shop_admin': isShopAdmin,
                };
                if (passwordCtrl.text.isNotEmpty) {
                  payload['password'] = passwordCtrl.text;
                }
                try {
                  await client.updateUser(user.userId, payload);
                  if (context.mounted) Navigator.pop(context);
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error: ${e.toString()}')));
                  }
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showLogs(BuildContext context, BackendApiClient client) async {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Activity Logs: ${user.name}'),
        content: SizedBox(
          width: double.maxFinite,
          height: 400,
          child: FutureBuilder<List<dynamic>>(
            future: client.getUserLogs(user.userId),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(child: Text('Error: ${snapshot.error}'));
              }
              final logs = snapshot.data ?? [];
              if (logs.isEmpty) {
                return const Center(child: Text('No activity found'));
              }
              return ListView.separated(
                itemCount: logs.length,
                separatorBuilder: (_, __) => const Divider(),
                itemBuilder: (context, index) {
                  final log = logs[index];
                  return ListTile(
                    title: Text(log['action'] ?? 'Unknown Action'),
                    subtitle: Text(log['created_at'] ?? ''),
                    dense: true,
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
        ],
      ),
    );
  }
}
