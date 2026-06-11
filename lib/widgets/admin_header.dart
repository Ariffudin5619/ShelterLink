import 'package:cloud_firestore/cloud_firestore.dart';
// firebase_auth removed: sign-out must only happen via explicit Sign Out button
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_theme.dart';

class AdminHeader extends StatelessWidget implements PreferredSizeWidget {
  final TextEditingController searchController;
  final void Function(String)? onSearchChanged;
  const AdminHeader({super.key, required this.searchController, this.onSearchChanged});

  @override
  Widget build(BuildContext context) {
    final isNarrow = MediaQuery.of(context).size.width < 520;

    // Compact, stable header: always show a manual back button and keep text flexible.
    return SafeArea(
      bottom: false,
      child: Material(
        color: Colors.transparent,
        child: Container(
          decoration: const BoxDecoration(gradient: AppGradients.adminBanner),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Always-visible manual back button: prefer popping the
              // navigation stack; if there's nothing to pop, replace the
              // current route with the landing route.
              IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
                onPressed: () {
                  if (Navigator.canPop(context)) {
                    Navigator.maybePop(context);
                  } else {
                    Navigator.pushReplacementNamed(context, '/');
                  }
                },
              ),

              const SizedBox(width: 6),

              // Title + subtitle in a Flexible to avoid overflow
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Title: single line, ellipsize if needed
                    Text(
                      'Admin • User Management',
                      style: GoogleFonts.poppins(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(children: [
                      Flexible(
                        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                          stream: FirebaseFirestore.instance.collection('users').snapshots(),
                          builder: (c, s) {
                            final count = s.data?.docs.length ?? 0;
                            return Text('$count users', style: GoogleFonts.poppins(color: Colors.white.withOpacity(0.95), fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      if (!isNarrow)
                        Expanded(child: Text('Manage roles, view activity, and audit actions', style: GoogleFonts.poppins(color: Colors.white.withOpacity(0.9), fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis)),
                    ])
                  ],
                ),
              ),

              // spacer to keep a balanced look (no controls on right)
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(72);
}
