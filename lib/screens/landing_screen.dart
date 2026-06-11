import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drc/utils/app_snackbar.dart';
import 'package:drc/constants/app_constants.dart';
import '../widgets/logo_widget.dart';

// Minimal LargeActionCard used on the landing page
class LargeActionCard extends StatelessWidget {
  final List<Color> colors;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const LargeActionCard({required this.colors, required this.icon, required this.title, required this.subtitle, required this.onTap, super.key});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 120),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 12, offset: const Offset(0, 6))],
        ),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: Colors.white.withOpacity(0.12), borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: Colors.white, size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(title, style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                    const SizedBox(height: 6),
                    Text(subtitle, style: GoogleFonts.poppins(color: Colors.white70, fontSize: 13)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward_ios, color: Colors.white70, size: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class LandingScreen extends StatefulWidget {
  const LandingScreen({super.key});

  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  static bool _autoRedirectDone = false;
  static bool _processing = false;

  @override
  void initState() {
    super.initState();
    if (!_autoRedirectDone) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _autoRedirectIfNeeded());
    }
  }

  Future<void> _autoRedirectIfNeeded() async {
    _autoRedirectDone = true;
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || user.isAnonymous) return;

      final doc = await FirebaseFirestore.instance.collection(AppConstants.collectionUsers).doc(user.uid).get();
      final role = (doc.exists && doc.data()?[AppConstants.fieldRole] is String)
          ? (doc.data()![AppConstants.fieldRole] as String).toLowerCase()
          : AppConstants.rolePublic;

      final route = AppConstants.roleDashboardRoutes[role] ?? '/';
      if (route != '/') {
        if (!mounted) return;
        Navigator.pushNamed(context, route);
      }
    } catch (_) {
      // ignore errors here
    }
  }

  static Future<void> _handleManagementEntry(BuildContext context) async {
    if (_processing) return;
    _processing = true;
    showDialog<void>(context: context, barrierDismissible: false, builder: (c) => const Center(child: CircularProgressIndicator()));
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || user.isAnonymous) {
        Navigator.of(context).pop();
        Navigator.pushNamed(context, '/login');
        return;
      }

      final doc = await FirebaseFirestore.instance.collection(AppConstants.collectionUsers).doc(user.uid).get();
      final role = (doc.exists && doc.data()?[AppConstants.fieldRole] is String)
          ? (doc.data()![AppConstants.fieldRole] as String).toLowerCase()
          : AppConstants.rolePublic;

      Navigator.of(context).pop();
      final route = AppConstants.roleDashboardRoutes[role] ?? '/';
      if (AppConstants.managementRoles.contains(role)) {
        Navigator.pushNamed(context, route);
      } else {
        AppSnackbar.showError(context, 'Access denied. Your account does not have management privileges.');
      }
    } catch (e) {
      Navigator.of(context).pop();
      AppSnackbar.showError(context, 'Error checking role: $e');
    } finally {
      _processing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24.0, horizontal: 24.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 8),
                  // Large logo in a glass circular container
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.06),
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 18, offset: const Offset(0, 8))],
                      border: Border.all(color: Colors.white.withOpacity(0.06)),
                    ),
                    padding: const EdgeInsets.all(22),
                    child: const SizedBox(
                      width: 180,
                      height: 180,
                      child: Center(child: LogoWidget(height: 140)),
                    ),
                  ).animate().fadeIn(duration: 360.ms),
                  const SizedBox(height: 32),

                  // Statistics section (real-time)
                  const _StatsSection(),
                  const SizedBox(height: 24),

                  // Public Portal card
                  LargeActionCard(
                    colors: const [Color(0xFF0D47A1), Color(0xFF42A5F5)],
                    icon: Icons.public,
                    title: 'Public Portal',
                    subtitle: 'Find shelters, request help,\nand access emergency resources.',
                    onTap: () => Navigator.pushNamed(context, '/public'),
                  ),
                  const SizedBox(height: 20),

                  // Admin / Officer Login card
                  LargeActionCard(
                    colors: const [Color(0xFFB71C1C), Color(0xFFFF8A80)],
                    icon: Icons.admin_panel_settings,
                    title: 'Admin / Officer Login',
                    subtitle: 'Manage shelters, incidents,\nresources, and users.',
                    onTap: () => _handleManagementEntry(context),
                  ),

                  const SizedBox(height: 120),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatsSection extends StatefulWidget {
  const _StatsSection({super.key});

  @override
  State<_StatsSection> createState() => _StatsSectionState();
}

class _StatsSectionState extends State<_StatsSection> {

  @override
  Widget build(BuildContext context) {
    final sheltersRef = FirebaseFirestore.instance.collection(AppConstants.collectionShelters);

    return StreamBuilder<QuerySnapshot>(
      stream: sheltersRef.snapshots(),
      builder: (ctx, snap) {
        final docs = snap.data?.docs ?? [];
        int activeShelters = 0;
        int volunteers = 0;
        for (final d in docs) {
          final data = d.data() as Map<String, dynamic>? ?? {};
          final isActive = data['isActive'];
          if (isActive == true) activeShelters++;
          final v = data['volunteers'];
          if (v is int) volunteers += v;
          else if (v is String) volunteers += int.tryParse(v) ?? 0;
        }

        // Animations use TweenAnimationBuilder below (no controllers)
        return Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 18, offset: const Offset(0, 8))],
            border: Border.all(color: Colors.black.withOpacity(0.03)),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 140),
            child: Row(
              mainAxisSize: MainAxisSize.max,
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Icon(Icons.home_work_rounded, color: Colors.blue.shade700, size: 28),
                      const SizedBox(height: 8),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: TweenAnimationBuilder<int>(
                          tween: IntTween(begin: 0, end: activeShelters),
                          duration: const Duration(milliseconds: 1200),
                          builder: (context, value, child) => Text(
                            value.toString(),
                            style: GoogleFonts.poppins(fontSize: 36, fontWeight: FontWeight.w800),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text('Active\nShelters', style: GoogleFonts.poppins(color: Colors.black54), textAlign: TextAlign.center, maxLines: 2),
                    ],
                  ),
                ),

                // Vertical divider
                Container(width: 1, height: 72, color: Colors.black12),

                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Icon(Icons.groups_rounded, color: Colors.purple.shade700, size: 28),
                      const SizedBox(height: 8),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: TweenAnimationBuilder<int>(
                          tween: IntTween(begin: 0, end: volunteers),
                          duration: const Duration(milliseconds: 1500),
                          builder: (context, value, child) => Text(
                            value.toString(),
                            style: GoogleFonts.poppins(fontSize: 36, fontWeight: FontWeight.w800),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text('Total\nVolunteers', style: GoogleFonts.poppins(color: Colors.black54), textAlign: TextAlign.center, maxLines: 2),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ).animate().fadeIn(duration: 320.ms);
      },
    );
  }
}
