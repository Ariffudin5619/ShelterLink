import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:drc/utils/app_snackbar.dart';
import 'package:drc/constants/app_constants.dart';
import '../services/activity_logger.dart';
import 'user_activity_screen.dart';
import '../theme/app_theme.dart';
import '../widgets/admin_header.dart';
import '../widgets/user_card.dart';
import '../widgets/shimmer_user_card.dart';
import '../widgets/search_filters.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final _searchController = TextEditingController();
  String _roleFilter = 'all';
  bool _loadingRole = true;

  @override
  void initState() {
    super.initState();
    _validateRole();
  }

  Future<void> _validateRole() async {
    setState(() => _loadingRole = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        if (mounted) Navigator.of(context).pushReplacementNamed('/');
        return;
      }
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final role = (doc.exists && doc.data()?['role'] is String)
          ? (doc.data()!['role'] as String)
          : 'public';
      if (role.toLowerCase() != 'admin') {
        if (mounted) {
          await showDialog<void>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('Access Denied'),
              content: const Text('Admin access required.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(c).pop(),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
          Navigator.of(context).pushReplacementNamed('/');
        }
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingRole = false);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingRole)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));

    // Admin module simplified: only a dedicated Users management page is shown.
    // Other admin pages (Overview, Reports, Shelters, Sensors, Analytics)
    // have been removed from the admin navigation per new requirements.

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(72),
        child: AdminHeader(
          searchController: _searchController,
          onSearchChanged: (v) => setState(() {}),
        ),
      ),
      // allow scaffold to resize when keyboard appears so we can account for viewInsets
      resizeToAvoidBottomInset: true,
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: _usersPage(),
          ),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: null,
      floatingActionButton: Container(
        margin: const EdgeInsets.only(right: 18, bottom: 12),
        child: FloatingActionButton.extended(
          onPressed: _onAddUser,
          backgroundColor: Colors.transparent,
          elevation: 0,
          label: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              gradient: AppGradients.adminBanner,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.12),
                  blurRadius: 12,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                const Icon(Icons.add, color: Colors.white),
                const SizedBox(width: 10),
                Text(
                  'Add User',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------- Pages ----------------
  Widget _usersPage() {
    // Use a CustomScrollView with slivers so the header/search area and
    // the user list are a single scrollable area. This prevents RenderFlex
    // overflow when the keyboard appears and makes the page fully scroll-safe.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .orderBy('createdAt', descending: true)
            .snapshots(),
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Error: ${snap.error}'));
          if (snap.connectionState == ConnectionState.waiting) {
            // show shimmer placeholders while loading
            return ListView.builder(
              itemCount: 6,
              itemBuilder: (_, __) => const ShimmerUserCard(),
            );
          }

          final allDocs = (snap.data?.docs ?? []);
          final docs = allDocs.where((d) {
            final data = d.data();
            final name = (data['fullName'] ?? data['name'] ?? '')
                .toString()
                .toLowerCase();
            final email = (data['email'] ?? '').toString().toLowerCase();
            if (_roleFilter != 'all' &&
                (data['role'] ?? 'public').toString().toLowerCase() !=
                    _roleFilter)
              return false;
            final q = _searchController.text.trim().toLowerCase();
            if (q.isEmpty) return true;
            return name.contains(q) || email.contains(q) || d.id.contains(q);
          }).toList();

          if (docs.isEmpty)
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 24),
                  Text(
                    'No users found',
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Invite teammates or create users using the button.',
                    style: GoogleFonts.poppins(color: Colors.grey),
                  ),
                ],
              ),
            );

          // include keyboard inset so list can scroll above FAB/keyboard
          // add extra space to ensure the extended FAB never overlaps list items
          final bottomPad =
              MediaQuery.of(context).padding.bottom +
              MediaQuery.of(context).viewInsets.bottom +
              160;

          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: const SizedBox(height: 6)),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: SearchFilters(
                    controller: _searchController,
                    roleFilter: _roleFilter,
                    onRoleSelected: (v) => setState(() => _roleFilter = v),
                    onSearch: (v) => setState(() {}),
                  ),
                ),
              ),
              SliverToBoxAdapter(child: const SizedBox(height: 8)),
              SliverPadding(
                padding: EdgeInsets.only(
                  bottom: bottomPad,
                  left: 4,
                  right: 4,
                  top: 6,
                ),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate((context, i) {
                    final doc = docs[i];
                    final data = doc.data();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: UserCard(
                        id: doc.id,
                        data: data,
                        onViewLogs: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => UserActivityScreen(
                              userId: doc.id,
                              userName: (data['fullName'] ?? data['name'] ?? '')
                                  .toString(),
                            ),
                          ),
                        ),
                      ),
                    );
                  }, childCount: docs.length),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _userCard(String id, Map<String, dynamic> data) {
    final name = (data['fullName'] ?? data['name'] ?? '').toString();
    final email = (data['email'] ?? '').toString();
    final role = (data['role'] ?? 'public').toString();
    final suspended = (data['isSuspended'] ?? false) as bool;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isSmall = constraints.maxWidth < 380;
        final card = Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: Colors.blue.shade50,
                  child: Text(
                    (name.isNotEmpty ? name[0] : '?').toUpperCase(),
                    style: GoogleFonts.poppins(
                      color: Colors.blue,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name.isNotEmpty ? name : email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        email.isNotEmpty ? email : 'UID: $id',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          color: Colors.grey[700],
                        ),
                      ),
                      const SizedBox(height: 8),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: isSmall ? 120 : 160,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            role.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.blue.shade700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 12),
                // actions column: role dropdown and circular buttons
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Builder(
                          builder: (ctx) {
                            final dropdownWidth = isSmall
                                ? (constraints.maxWidth * 0.36)
                                : 105.0;
                            return SizedBox(
                              width: dropdownWidth,
                              child: DropdownButtonFormField<String>(
                                value: role,
                                isExpanded: true,
                                decoration: InputDecoration(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  filled: true,
                                  fillColor: Colors.white,
                                ),
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black87,
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'admin',
                                    child: Text('Admin'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'officer',
                                    child: Text('Officer'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'public',
                                    child: Text('Public'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'shelter_manager',
                                    child: Text(
                                      'Shelter',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                                onChanged: (v) async {
                                  if (v == null) return;
                                  await FirebaseFirestore.instance
                                      .collection('users')
                                      .doc(id)
                                      .update({'role': v});
                                  // Log role change
                                  await ActivityLoggerService.instance
                                      .logAction(
                                        actionType: 'ROLE_CHANGED',
                                        description:
                                            'Role changed to $v for user $name',
                                        userId: id,
                                        userName: name.isNotEmpty
                                            ? name
                                            : email,
                                        userRole: v,
                                        targetId: id,
                                        targetType: 'user',
                                      );
                                },
                              ),
                            );
                          },
                        ),

                        // Suspend/unsuspend
                        Material(
                          color: suspended
                              ? Colors.amber.shade100
                              : Colors.transparent,
                          shape: const CircleBorder(),
                          child: IconButton(
                            tooltip: suspended
                                ? 'Unsuspend user'
                                : 'Suspend user',
                            onPressed: () async {
                              if (!suspended) {
                                // prompt for reason
                                final reason = await showDialog<String?>(
                                  context: context,
                                  builder: (c) => AlertDialog(
                                    title: const Text('Suspend user'),
                                    content: TextField(
                                      decoration: const InputDecoration(
                                        hintText: 'Reason for suspension',
                                      ),
                                      autofocus: true,
                                      maxLines: 3,
                                      onSubmitted: (v) => Navigator.pop(c, v),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(c, null),
                                        child: const Text('Cancel'),
                                      ),
                                      ElevatedButton(
                                        onPressed: () => Navigator.pop(
                                          c,
                                          'Violation of policy',
                                        ),
                                        child: const Text('Suspend'),
                                      ),
                                    ],
                                  ),
                                );
                                if (reason == null) return;
                                final adminUid =
                                    FirebaseAuth.instance.currentUser?.uid;
                                await FirebaseFirestore.instance
                                    .collection('users')
                                    .doc(id)
                                    .update({
                                      'isSuspended': true,
                                      'accountStatus': 'suspended',
                                      'suspendedAt':
                                          FieldValue.serverTimestamp(),
                                      'suspendedBy': adminUid,
                                      'suspensionReason': reason,
                                    });
                                await ActivityLoggerService.instance.logAction(
                                  actionType: 'USER_SUSPENDED',
                                  description:
                                      'Suspended account for ${name.isNotEmpty ? name : email}: $reason',
                                  userId: id,
                                  userName: name.isNotEmpty ? name : email,
                                  userRole: role,
                                  targetId: id,
                                  targetType: 'user',
                                  metadata: {
                                    'reason': reason,
                                    'previousStatus': 'active',
                                    'newStatus': 'suspended',
                                  },
                                );
                              } else {
                                await FirebaseFirestore.instance
                                    .collection('users')
                                    .doc(id)
                                    .update({
                                      'isSuspended': false,
                                      'accountStatus': 'active',
                                      'suspendedAt': null,
                                      'suspendedBy': null,
                                      'suspensionReason': null,
                                    });
                                await ActivityLoggerService.instance.logAction(
                                  actionType: 'USER_UNSUSPENDED',
                                  description:
                                      'Unsuspended account for ${name.isNotEmpty ? name : email}',
                                  userId: id,
                                  userName: name.isNotEmpty ? name : email,
                                  userRole: role,
                                  targetId: id,
                                  targetType: 'user',
                                  metadata: {
                                    'previousStatus': 'suspended',
                                    'newStatus': 'active',
                                  },
                                );
                              }
                            },
                            icon: Icon(
                              suspended ? Icons.lock : Icons.lock_open,
                              color: Colors.amber.shade700,
                              size: 20,
                            ),
                          ),
                        ),

                        // Delete
                        Material(
                          color: Colors.transparent,
                          shape: const CircleBorder(),
                          child: IconButton(
                            tooltip: 'Delete user',
                            onPressed: () async {
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (c) => AlertDialog(
                                  title: const Text('Delete user'),
                                  content: Text('Delete $email?'),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(c, false),
                                      child: const Text('Cancel'),
                                    ),
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.redAccent,
                                      ),
                                      onPressed: () => Navigator.pop(c, true),
                                      child: const Text('Delete'),
                                    ),
                                  ],
                                ),
                              );
                              if (ok ?? false) {
                                // Log deletion and then delete the user document
                                await ActivityLoggerService.instance.logAction(
                                  actionType: 'ACCOUNT_DELETED',
                                  description:
                                      'Deleted user ${name.isNotEmpty ? name : email}',
                                  userId: id,
                                  userName: name.isNotEmpty ? name : email,
                                  userRole: role,
                                  targetId: id,
                                  targetType: 'user',
                                );
                                await FirebaseFirestore.instance
                                    .collection('users')
                                    .doc(id)
                                    .delete();
                              }
                            },
                            icon: const Icon(
                              Icons.delete_outline,
                              color: Colors.redAccent,
                              size: 20,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        );

        // Make the whole card tappable to open the user's activity history.
        final tappable = GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => UserActivityScreen(userId: id)),
            );
          },
          child: card,
        );

        if (isSmall) {
          // vertical stacked layout for tiny widths
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [tappable, const SizedBox(height: 8)],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: tappable,
        );
      },
    );
  }

  // ---------------- Actions ----------------
  // Admin UI is read-only for reports; officers handle status updates.

  Future<void> _onAddUser() async {
    // Show a dialog with a user creation form. Uses a callable Cloud Function
    // `createUser` to securely create the Auth account and Firestore document.
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
        builder: (c) {
        final _nameCtrl = TextEditingController();
        final _displayNameCtrl = TextEditingController();
        final _phoneCtrl = TextEditingController();
        final _emailCtrl = TextEditingController();
        final _passwordCtrl = TextEditingController();
        String _role = AppConstants.rolePublic;
        bool _loading = false;

        return StatefulBuilder(
          builder: (ctx, setState) {
            return AlertDialog(
              title: Text(
                'Create user',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(labelText: 'Full name *'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _displayNameCtrl,
                      decoration: const InputDecoration(labelText: 'Display name *'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _emailCtrl,
                      decoration: const InputDecoration(labelText: 'Email'),
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _phoneCtrl,
                      decoration: const InputDecoration(labelText: 'Phone number'),
                      keyboardType: TextInputType.phone,
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _passwordCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Temporary password (min 8 chars) *',
                      ),
                      obscureText: true,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: _role,
                      items: const [
                        DropdownMenuItem(value: 'admin', child: Text('Admin')),
                        DropdownMenuItem(
                          value: 'officer',
                          child: Text('Officer'),
                        ),
                        DropdownMenuItem(
                          value: 'shelter_manager',
                          child: Text('Shelter Manager'),
                        ),
                        DropdownMenuItem(
                          value: 'public',
                          child: Text('Public'),
                        ),
                      ],
                      onChanged: (v) =>
                          setState(() => _role = v ?? AppConstants.rolePublic),
                      decoration: const InputDecoration(labelText: 'Role'),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: _loading
                      ? null
                      : () {
                          _nameCtrl.dispose();
                          _emailCtrl.dispose();
                          _passwordCtrl.dispose();
                          Navigator.pop(ctx);
                        },
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: _loading
                      ? null
                      : () async {
                          final name = _nameCtrl.text.trim();
                          final email = _emailCtrl.text.trim().toLowerCase();
                          final password = _passwordCtrl.text;
                          final displayName = _displayNameCtrl.text.trim();
                          final phone = _phoneCtrl.text.trim();
                          if (name.isEmpty ||
                              displayName.isEmpty ||
                              email.isEmpty ||
                              password.length < 8) {
                            AppSnackbar.showError(
                              context,
                              'Please provide full name, display name, valid email and a password with at least 8 characters.',
                            );
                            return;
                          }

                          setState(() => _loading = true);

                          try {
                            // Pre-check duplicate email in Firestore users collection (Auth duplicate check performed server-side)
                            final q = await FirebaseFirestore.instance
                                .collection('users')
                                .where('email', isEqualTo: email)
                                .limit(1)
                                .get();
                            if (q.docs.isNotEmpty) {
                              AppSnackbar.showError(
                                context,
                                'An account with that email already exists.',
                              );
                              setState(() => _loading = false);
                              return;
                            }

                            // Call callable Cloud Function to create user securely (server-side also checks Auth duplicates)
                            final functions = FirebaseFunctions.instance;
                            final callable = functions.httpsCallable(
                              'createUser',
                            );
                            final result = await callable
                                .call(<String, dynamic>{
                                  'email': email,
                                  'password': password,
                                  'fullName': name,
                                  'displayName': displayName,
                                  'phoneNumber': phone,
                                  'role': _role,
                                  // optional: provide a continueUrl for verification link
                                  'continueUrl': '${Uri.base.origin}/',
                                });

                            final createdEmail =
                                result.data != null &&
                                    result.data['email'] != null
                                ? result.data['email']
                                : email;
                            AppSnackbar.showSuccess(
                              context,
                              'User created: $createdEmail',
                            );

                            // If the function returned a verification link, offer to copy/open it
                            try {
                              final link = result.data != null ? result.data['verificationLink'] : null;
                              if (link != null) {
                                // copy to clipboard
                                await Clipboard.setData(ClipboardData(text: link));
                                AppSnackbar.showSuccess(context, 'Verification link copied to clipboard');
                                // offer to open mail client
                                final mailto = Uri(
                                  scheme: 'mailto',
                                  path: '',
                                  queryParameters: {
                                    'subject': 'Please verify your email',
                                    'body': 'Please verify your account by clicking the following link:\n\n$link'
                                  },
                                );
                                if (await canLaunchUrl(mailto)) {
                                  // open mail client if available
                                  launchUrl(mailto);
                                }
                              }
                            } catch (_) {}

                            // Log the creation
                            try {
                              await ActivityLoggerService.instance.logAction(
                                actionType: 'USER_CREATED',
                                description:
                                    'Created user $createdEmail with role=$_role',
                                userId: result.data != null
                                    ? result.data['uid']
                                    : null,
                                userName: name,
                                userRole: _role,
                                targetId: result.data != null
                                    ? result.data['uid']
                                    : null,
                                targetType: 'user',
                              );
                            } catch (_) {}

                            // Close dialog
                            _nameCtrl.dispose();
                            _emailCtrl.dispose();
                            _passwordCtrl.dispose();
                            Navigator.pop(ctx);
                          } on FirebaseAuthException catch (e) {
                            AppSnackbar.showError(
                              context,
                              e.message ?? 'Authentication error',
                            );
                            setState(() => _loading = false);
                          } on FirebaseFunctionsException catch (fe) {
                            AppSnackbar.showError(
                              context,
                              fe.message ?? 'Failed to create user',
                            );
                            setState(() => _loading = false);
                          } catch (e) {
                            AppSnackbar.showError(
                              context,
                              'Failed to create user: $e',
                            );
                            setState(() => _loading = false);
                          }
                        },
                  child: Builder(
                    builder: (bctx) {
                      return _loading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Text('Create');
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
