import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:drc/utils/app_snackbar.dart';
import 'report_history_page.dart';
import '../widgets/edit_profile_modal.dart';

/// ProfilePage: modern, polished profile UI while preserving existing data and actions.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  User? get _user => FirebaseAuth.instance.currentUser;

  Future<void> _signOut() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Sign out'),
        content: const Text('Are you sure you want to sign out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/public', (r) => false);
  }

  @override
  Widget build(BuildContext context) {
    // Protect the profile page: ensure the current user's email is verified.
    Future.microtask(() async {
      final u = FirebaseAuth.instance.currentUser;
      if (u != null) {
        try {
          await u.reload();
          final reloaded = FirebaseAuth.instance.currentUser;
          debugPrint('Email verified: ${reloaded?.emailVerified}');
          if (reloaded != null && !reloaded.emailVerified) {
            debugPrint('Blocking access because email is not verified');
            await FirebaseAuth.instance.signOut();
            if (!mounted) return;
            AppSnackbar.showError(context, 'Please verify your email before signing in.');
            Navigator.pushNamedAndRemoveUntil(context, '/login', (r) => false);
          }
        } catch (e) {
          // ignore: avoid_print
          print('profile_page: email verification check failed: $e');
        }
      }
    });
    if (_user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: const Center(child: Text('Not signed in')),
      );
    }

    final uid = _user!.uid;
    final email = _user!.email ?? '';

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.background,
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .snapshots(),
        builder: (context, snap) {
          if (snap.hasError)
            return const Center(child: Text('Failed to load profile'));
          if (!snap.hasData || !snap.data!.exists)
            return const Center(child: CircularProgressIndicator());

          final data = snap.data!.data() ?? {};
          final fullName =
              data['fullName'] as String? ??
              data['name'] as String? ??
              'Unnamed User';
          final phone = data['phoneNumber'] as String? ?? '';
          final role = data['role'] as String? ?? 'public';
          final createdAt = data['createdAt'] as Timestamp?;
          final joined = createdAt != null ? (createdAt.toDate()) : null;
          final emailVerified =
              (_user!.emailVerified) || (data['emailVerified'] == true);

          // Compute a responsive expanded height for the SliverAppBar so the
          // header content (avatar, badges, member-since) always fits on
          // small screens and when the user increases font scaling.
          final headerHeight = math.min(
            340.0,
            MediaQuery.of(context).size.height * 0.38,
          );

          return CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                // Use the computed responsive height instead of a fixed value.
                expandedHeight: headerHeight,
                backgroundColor: Colors.transparent,
                elevation: 0,
                automaticallyImplyLeading: false,
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new),
                  onPressed: () => Navigator.maybePop(context),
                ),
                actions: [
                  IconButton(
                    onPressed: _signOut,
                    icon: const Icon(Icons.logout),
                  ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  collapseMode: CollapseMode.parallax,
                  // Pass headerHeight so the header can size its internals
                  // based on available space and avoid overflow.
                  background: _buildHeader(
                    context,
                    fullName,
                    email,
                    role,
                    emailVerified,
                    joined,
                    headerHeight,
                  ),
                ),
              ),

              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    _buildSectionTitle('Emergency Activity'),
                    const SizedBox(height: 8),
                    _buildEmergencyCard(email),
                    const SizedBox(height: 16),
                    _buildSectionTitle('Account Status'),
                    const SizedBox(height: 8),
                    _buildAccountCard(phone, joined),
                    const SizedBox(height: 16),
                    _buildSectionTitle('Quick Actions'),
                    const SizedBox(height: 8),
                    _buildQuickActions(context),
                    const SizedBox(height: 24),
                  ]),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Build a responsive header for the SliverAppBar.
  ///
  /// The `availableHeight` tells the header how much vertical space it may
  /// occupy so the internals can adapt (avatar size, spacing, wrapping).
  Widget _buildHeader(
    BuildContext context,
    String fullName,
    String email,
    String role,
    bool emailVerified,
    DateTime? joined,
    double availableHeight,
  ) {
    final gradient = LinearGradient(
      colors: [
        Theme.of(context).colorScheme.primary,
        Theme.of(context).colorScheme.primaryContainer,
      ],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );

    // Determine sizes based on available width/height to remain responsive.
    final width = MediaQuery.of(context).size.width;
    final avatarRadius = math.max(40.0, math.min(56.0, width * 0.14));
    final verticalPadding = math.max(8.0, availableHeight * 0.04);

    final initial = (fullName.isNotEmpty ? fullName[0].toUpperCase() : 'U');

    return Container(
      decoration: BoxDecoration(gradient: gradient),
      // Constrain the header to the computed availableHeight so children
      // won't overflow when font scaling is large.
      child: SizedBox(
        height: availableHeight,
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              verticalPadding,
              20,
              verticalPadding,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.max,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Avatar
                Material(
                  elevation: 8,
                  shape: const CircleBorder(),
                  shadowColor: Colors.black45,
                  child: CircleAvatar(
                    radius: avatarRadius,
                    backgroundColor: Theme.of(context).colorScheme.onPrimary,
                    child: Text(
                      initial,
                      style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontSize: avatarRadius * 0.7,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 8),

                // Name and email — wrap/flexible so long names or font-scaling don't overflow.
                Flexible(
                  flex: 0,
                  child: Column(
                    children: [
                      Text(
                        fullName,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: width * 0.86),
                        child: Text(
                          email,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(
                            color: Colors.white70,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 8),

                // Badges use Wrap so they can flow to another line on narrow screens.
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black26.withOpacity(0.06),
                            blurRadius: 6,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.person_outline,
                            size: 14,
                            color: Colors.white70,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            role.toUpperCase(),
                            style: GoogleFonts.poppins(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (emailVerified)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black26.withOpacity(0.06),
                              blurRadius: 6,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.verified,
                              size: 14,
                              color: Colors.greenAccent,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'VERIFIED',
                              style: GoogleFonts.poppins(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),

                const Spacer(),

                // Member since: keep it anchored inside the header and provide
                // a little bottom padding so it never clips.
                if (joined != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6.0),
                    child: Text(
                      'Member since ${joined.year}-${joined.month.toString().padLeft(2, '0')}-${joined.day.toString().padLeft(2, '0')}',
                      style: GoogleFonts.poppins(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) => Text(
    title,
    style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700),
  );

  Widget _buildEmergencyCard(String email) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: uid != null
            ? FirebaseFirestore.instance
                  .collection('reports')
                  .where('userId', isEqualTo: uid)
                  .orderBy('createdAt', descending: true)
                  .snapshots()
            : Stream<QuerySnapshot<Map<String, dynamic>>>.empty(),
        builder: (c, s) {
          if (s.hasError)
            return Center(
              child: Text(
                'Failed to load',
                style: GoogleFonts.poppins(color: Colors.grey[700]),
              ),
            );
          if (!s.hasData)
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Reports submitted',
                      style: GoogleFonts.poppins(color: Colors.grey[700]),
                    ),
                    const SizedBox(height: 6),
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(),
                    ),
                  ],
                ),
                const SizedBox(),
              ],
            );

          final docs = s.data!.docs;
          final total = docs.length;
          int pending = 0, resolved = 0, inProgress = 0, rejected = 0;
          for (final d in docs) {
            final st = (d.data()['status'] ?? '').toString().toLowerCase();
            if (st == 'pending')
              pending++;
            else if (st == 'resolved')
              resolved++;
            else if (st == 'in_progress' || st == 'in progress')
              inProgress++;
            else if (st == 'rejected')
              rejected++;
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Reports Submitted',
                        style: GoogleFonts.poppins(color: Colors.grey[700]),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '$total',
                        style: GoogleFonts.poppins(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Active Emergencies',
                        style: GoogleFonts.poppins(color: Colors.grey[700]),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '$inProgress',
                        style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Pending: $pending', style: GoogleFonts.poppins()),
                  Text('Resolved: $resolved', style: GoogleFonts.poppins()),
                  Text('Rejected: $rejected', style: GoogleFonts.poppins()),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildAccountCard(String phone, DateTime? joined) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                'Phone',
                style: GoogleFonts.poppins(color: Colors.grey[700]),
              ),
              const Spacer(),
              Text(
                phone.isNotEmpty ? phone : 'Not set',
                style: GoogleFonts.poppins(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                'Joined',
                style: GoogleFonts.poppins(color: Colors.grey[700]),
              ),
              const Spacer(),
              Text(
                joined != null
                    ? '${joined.year}-${joined.month.toString().padLeft(2, '0')}-${joined.day.toString().padLeft(2, '0')}'
                    : 'Unknown',
                style: GoogleFonts.poppins(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActions(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final twoColumn = maxWidth > 420;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: twoColumn ? (maxWidth / 2) - 12 : null,
              child: _actionPill(
                  Icons.edit,
                  'Edit Profile',
                  onPressed: () async {
                    // open modal bottom sheet for editing profile
                    final res = await showModalBottomSheet<bool>(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => const EditProfileModal(),
                    );
                    if (res == true) {
                      // optional: show confirmation
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile updated')));
                    }
                  },
                ),
            ),
            SizedBox(
              width: twoColumn ? (maxWidth / 2) - 12 : null,
              child: _actionPill(
                Icons.contacts,
                'Emergency Contacts',
                onPressed: () =>
                    Navigator.pushNamed(context, '/emergency_contacts'),
              ),
            ),
            SizedBox(
              width: twoColumn ? (maxWidth / 2) - 12 : null,
              child: _actionPill(
                Icons.bookmark,
                'Saved Shelters',
                onPressed: () =>
                    Navigator.pushNamed(context, '/saved_shelters'),
              ),
            ),
            SizedBox(
              width: twoColumn ? (maxWidth / 2) - 12 : null,
              child: _actionPill(
                Icons.history,
                'Report History',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ReportHistoryPage()),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _actionPill(IconData icon, String label, {VoidCallback? onPressed}) {
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        elevation: 3,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 200.ms);
  }

  // Bottom sign-out removed — use AppBar action to sign out instead.
}
