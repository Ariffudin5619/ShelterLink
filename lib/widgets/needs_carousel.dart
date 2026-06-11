import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:drc/utils/app_snackbar.dart';
import 'need_card.dart';

// NeedsCarousel: tries an ordered collectionGroup stream first.
// If Firestore responds with a 'requires a COLLECTION_GROUP_DESC index' error,
// it falls back to a simpler un-ordered collectionGroup query to avoid crashing the UI.
class NeedsCarousel extends StatefulWidget {
  final int limit;
  const NeedsCarousel({super.key, this.limit = 20});

  @override
  State<NeedsCarousel> createState() => _NeedsCarouselState();
}

class _NeedsCarouselState extends State<NeedsCarousel> {
  late Stream<QuerySnapshot<Map<String, dynamic>>> _stream;
  bool _usingFallback = false;

  @override
  void initState() {
    super.initState();
    _stream = FirebaseFirestore.instance
        .collectionGroup('needs')
        .orderBy('timestamp', descending: true)
        .limit(widget.limit)
        .snapshots();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _stream,
      builder: (context, snap) {
        if (snap.hasError) {
          final err = snap.error.toString();
          // Detect Firestore index requirement and switch to fallback once
          if (!_usingFallback && (err.contains('COLLECTION_GROUP_DESC') || err.contains('failed-precondition') || err.contains('collection_group_desc') || err.contains('requires a COLLECTION_GROUP_DESC index'))) {
            // Switch to fallback un-ordered query to avoid blocking the UI.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              setState(() {
                _usingFallback = true;
                _stream = FirebaseFirestore.instance.collectionGroup('needs').limit(widget.limit).snapshots();
              });
            });
            // Inform developer/user briefly
            AppSnackbar.showInfo(context, 'Firestore index required for ordered needs query — using fallback. Create the suggested index in Firebase Console for best results.', duration: const Duration(seconds: 6));
            // show a loading indicator while we switch
            return const Center(child: CircularProgressIndicator());
          }
          return Center(child: Text('Failed to load needs: ${snap.error}'));
        }
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final docs = snap.data!.docs;
        if (docs.isEmpty) return const Center(child: Text('No needs reported'));
        final items = docs.map((d) => d.data()).toList();
        return ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          scrollDirection: Axis.horizontal,
          itemBuilder: (context, index) {
            final n = items[index];
            return NeedCard(
              item: (n['item'] ?? '').toString(),
              shelterName: (n['shelterName'] ?? '').toString(),
              shelterId: (n['shelterId'] ?? n['shelter_id'] ?? n['shelter'] ?? '').toString(),
              quantity: n['quantity']?.toString() ?? '',
              urgent: n['urgent'] == true,
              timestamp: (n['timestamp'] is Timestamp) ? (n['timestamp'] as Timestamp).toDate() : (n['timestamp'] is int ? DateTime.fromMillisecondsSinceEpoch(n['timestamp'] as int) : null),
            );
          },
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemCount: items.length,
        );
      },
    );
  }
}
