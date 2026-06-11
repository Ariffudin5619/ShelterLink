import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:drc/utils/app_snackbar.dart';
import '../widgets/shelter_card.dart';
import '../data/malaysia_regions.dart';

class ShelterListScreen extends StatefulWidget {
  const ShelterListScreen({super.key});

  @override
  State<ShelterListScreen> createState() => _ShelterListScreenState();
}

class _ShelterListScreenState extends State<ShelterListScreen> {
  String _state = 'All Negeri';
  String _district = 'All Districts';
  bool _online = true;
  Timer? _connectivityTimer;
  DateTime? _lastOnlineCheck;

  // Hardcoded Malaysia states and their districts (constants)
  // Use the shared malaysiaRegions map to avoid duplication
  // (imported from lib/data/malaysia_regions.dart)

  List<String> get _stateOptions => [
    'All Negeri',
    ...malaysiaRegions.keys.toList(),
  ];

  List<String> get _districtOptions {
    if (_state == 'All Negeri') return ['All Districts'];
    final list = malaysiaRegions[_state];
    if (list == null || list.isEmpty) return ['All Districts'];
    return ['All Districts', ...list];
  }

  // Fetch shelters from Firestore `Map` collection instead of using dummy data.

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spacer = const SizedBox(height: 12);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Shelters',
          style: GoogleFonts.poppins(
            color: Colors.black87,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black87),
        centerTitle: false,
      ),
      body: SafeArea(
        bottom: true,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              // connectivity timer is started in initState to avoid calling
              // setState during the build phase.
              const SizedBox.shrink(),
              Row(
                children: [
                  Expanded(
                    child: _styledDropdown(
                      label: 'State',
                      items: _stateOptions,
                      value: _state,
                      onChanged: (v) => setState(() {
                        _state = v ?? 'All Negeri';
                        _district = 'All Districts';
                      }),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _styledDropdown(
                      label: 'District',
                      items: _districtOptions,
                      value: _district,
                      onChanged: (v) =>
                          setState(() => _district = v ?? 'All Districts'),
                    ),
                  ),
                ],
              ),
              spacer,
              Expanded(
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance
                      .collection('shelters')
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError)
                      return Center(child: Text('Error: ${snapshot.error}'));
                    if (snapshot.connectionState == ConnectionState.waiting)
                      return const Center(child: CircularProgressIndicator());

                    final docs = snapshot.data?.docs ?? [];
                    final items = docs.map((d) {
                      final data = d.data();
                      // prefer 'shelterName' but fallback to legacy 'name'
                      String name =
                          (data['shelterName'] ??
                                  data['sheltername'] ??
                                  data['name'] ??
                                  data['Name'] ??
                                  d.id)
                              .toString();
                      // migrate legacy 'name' -> 'shelterName' if needed
                      if ((data['shelterName'] == null ||
                              (data['shelterName'] as String).isEmpty) &&
                          (data['name'] != null)) {
                        FirebaseFirestore.instance
                            .collection('shelters')
                            .doc(d.id)
                            .update({
                              'shelterName': data['name'],
                              'name': FieldValue.delete(),
                            })
                            .catchError((_) {});
                      }
                      String address =
                          (data['address'] ??
                                  data['Address'] ??
                                  data['district'] ??
                                  data['District'] ??
                                  '')
                              .toString();
                      String? image =
                          (data['image_url'] ??
                                  data['imageUrl'] ??
                                  data['image'])
                              ?.toString();
                      final resources = <String, int>{};
                      final beds =
                          data['Beds'] ??
                          data['beds'] ??
                          data['beds_available'];
                      if (beds != null) {
                        if (beds is int)
                          resources['Beds'] = beds;
                        else if (beds is String)
                          resources['Beds'] = int.tryParse(beds) ?? 0;
                      }
                      final capacity = data['Capacity'] ?? data['capacity'];
                      if (capacity != null) {
                        if (capacity is int)
                          resources['Capacity'] = capacity;
                        else if (capacity is String)
                          resources['Capacity'] = int.tryParse(capacity) ?? 0;
                      }
                      return Shelter(
                        id: d.id,
                        name: name,
                        address: address,
                        district: (data['district'] ?? data['District'])
                            ?.toString(),
                        state: (data['state'] ?? data['State'])?.toString(),
                        imageUrl: image,
                        resources: resources,
                      );
                    }).toList();

                    final filtered = items.where((s) {
                      if (_state != 'All Negeri') {
                        final stateField =
                            (docs
                                        .firstWhere((d) => d.id == s.id)
                                        .data()['State'] ??
                                    docs
                                        .firstWhere((d) => d.id == s.id)
                                        .data()['state'])
                                ?.toString() ??
                            '';
                        if (!stateField.contains(_state)) return false;
                      }
                      if (_district != 'All Districts') {
                        final districtField =
                            (docs
                                        .firstWhere((d) => d.id == s.id)
                                        .data()['District'] ??
                                    docs
                                        .firstWhere((d) => d.id == s.id)
                                        .data()['district'])
                                ?.toString() ??
                            '';
                        if (!districtField.contains(_district)) return false;
                      }
                      return true;
                    }).toList();

                    final bool isFromCache =
                        snapshot.data?.metadata.isFromCache ?? false;

                    if (filtered.isEmpty) {
                      if (isFromCache && !_online) {
                        return Column(
                          children: [
                            Container(
                              width: double.infinity,
                              color: Colors.amber.shade100,
                              padding: const EdgeInsets.symmetric(
                                vertical: 8,
                                horizontal: 12,
                              ),
                              child: Row(
                                children: const [
                                  Icon(Icons.cloud_off, color: Colors.black54),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Offline: no cached shelters available',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Expanded(
                              child: Center(child: Text('No cached shelters')),
                            ),
                          ],
                        );
                      }
                      return const Center(child: Text('No shelters found'));
                    }

                    return LayoutBuilder(
                      builder: (context, gridConstraints) {
                        final bottomInset =
                            MediaQuery.of(context).viewPadding.bottom +
                            MediaQuery.of(context).viewInsets.bottom;
                        // Responsive cross axis count
                        final width = gridConstraints.maxWidth;
                        final crossAxis = width > 800
                            ? 4
                            : (width > 600 ? 3 : 2);
                        final itemAspect = 0.88;

                        Widget grid = GridView.builder(
                          padding: EdgeInsets.only(bottom: bottomInset + 16),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: crossAxis,
                                mainAxisSpacing: 12,
                                crossAxisSpacing: 12,
                                childAspectRatio: itemAspect,
                              ),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final s = filtered[index];
                            return Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: () => Navigator.pushNamed(
                                  context,
                                  '/shelter_detail',
                                  arguments: s.id,
                                ),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(20),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withOpacity(0.05),
                                        blurRadius: 10,
                                        offset: const Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      // Top image/icon area
                                      // Image area with bookmark button overlay
                                      SizedBox(
                                        height: 96,
                                        child: ClipRRect(
                                          borderRadius:
                                              const BorderRadius.vertical(
                                                top: Radius.circular(20),
                                              ),
                                          child: Stack(
                                            children: [
                                              Positioned.fill(
                                                child:
                                                    s.imageUrl != null &&
                                                        s.imageUrl!.isNotEmpty
                                                    ? Image.network(
                                                        s.imageUrl!,
                                                        fit: BoxFit.cover,
                                                        errorBuilder:
                                                            (_, __, ___) =>
                                                                _defaultIconArea(),
                                                      )
                                                    : _defaultIconArea(),
                                              ),

                                              // Bookmark top-right
                                              Positioned(
                                                top: 8,
                                                right: 8,
                                                child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                                                  stream: FirebaseAuth.instance.currentUser != null
                                                      ? FirebaseFirestore.instance
                                                          .collection('users')
                                                          .doc(FirebaseAuth.instance.currentUser!.uid)
                                                          .collection('saved_shelters')
                                                          .doc(s.id)
                                                          .snapshots()
                                                      : Stream<DocumentSnapshot<Map<String, dynamic>>>.empty(),
                                                  builder: (context, snap) {
                                                    final saved = snap.hasData && snap.data!.exists;
                                                    return Material(
                                                      color: Colors.white.withOpacity(0.08),
                                                      shape: const CircleBorder(),
                                                      elevation: 4,
                                                      child: InkWell(
                                                        customBorder: const CircleBorder(),
                                                        onTap: () async {
                                                          final user = FirebaseAuth.instance.currentUser;
                                                          if (user == null) {
                                                            if (context.mounted) AppSnackbar.showWarning(context, 'Sign in to save shelters');
                                                            return;
                                                          }
                                                          final ref = FirebaseFirestore.instance
                                                              .collection('users')
                                                              .doc(user.uid)
                                                              .collection('saved_shelters')
                                                              .doc(s.id);
                                                          try {
                                                            if (saved) {
                                                              await ref.delete();
                                                              if (context.mounted) AppSnackbar.showInfo(context, 'Shelter removed from favorites');
                                                            } else {
                                                              await ref.set({
                                                                'shelterId': s.id,
                                                                'shelterName': s.name,
                                                                'district': s.district ?? '',
                                                                'state': s.state ?? '',
                                                                'savedAt': FieldValue.serverTimestamp(),
                                                              });
                                                              if (context.mounted) AppSnackbar.showSuccess(context, 'Shelter added to favorites');
                                                            }
                                                          } catch (e) {
                                                            if (context.mounted) AppSnackbar.showError(context, 'Failed: $e');
                                                          }
                                                        },
                                                        child: Padding(
                                                          padding: const EdgeInsets.all(8.0),
                                                          child: Icon(
                                                            saved ? Icons.bookmark : Icons.bookmark_outline,
                                                            size: 18,
                                                            color: saved ? Theme.of(context).colorScheme.primary : Colors.white,
                                                          ),
                                                        ),
                                                      ),
                                                    ).animate().scale(duration: 180.ms, curve: Curves.easeOut);
                                                  },
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      // Bottom content
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12.0,
                                          vertical: 10,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              s.name,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: GoogleFonts.poppins(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              s.address.isEmpty
                                                  ? 'Unknown district'
                                                  : s.address,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: GoogleFonts.poppins(
                                                fontSize: 12,
                                                color: Colors.grey[600],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ).animate().fadeIn(
                              duration: 250.ms,
                              delay: (index * 40).ms,
                            );
                          },
                        );

                        if (isFromCache && !_online) {
                          return Column(
                            children: [
                              Container(
                                width: double.infinity,
                                color: Colors.amber.shade100,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                  horizontal: 12,
                                ),
                                child: Row(
                                  children: const [
                                    Icon(
                                      Icons.cloud_off,
                                      color: Colors.black54,
                                    ),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Offline: showing cached shelters',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(child: grid),
                            ],
                          );
                        }

                        return grid;
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    // Start connectivity checks after the first frame to avoid
    // calling setState during build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureConnectivityTimer();
    });
  }

  void _ensureConnectivityTimer() {
    if (_connectivityTimer != null) return;
    // run an initial check and then periodic checks
    _checkOnline();
    _connectivityTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _checkOnline();
    });
  }

  Future<void> _checkOnline() async {
    final now = DateTime.now();
    if (_lastOnlineCheck != null &&
        now.difference(_lastOnlineCheck!).inSeconds < 5)
      return;
    _lastOnlineCheck = now;
    bool online = true;
    try {
      final result = await InternetAddress.lookup('example.com');
      online = result.isNotEmpty && result[0].rawAddress.isNotEmpty;
    } catch (_) {
      online = false;
    }
    if (!mounted) return;
    if (online != _online) setState(() => _online = online);
  }

  @override
  void dispose() {
    _connectivityTimer?.cancel();
    super.dispose();
  }

  Widget _defaultIconArea() {
    return Center(
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 6,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: const Icon(Icons.home, color: Colors.blueAccent, size: 30),
      ),
    );
  }

  Widget _buildDropdown(
    String label,
    List<String> items,
    String value,
    ValueChanged<String?> onChanged,
  ) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
      ),
      child: DropdownButtonHideUnderline(
        child: SizedBox(
          height: 40,
          child: DropdownButton<String>(
            value: value,
            isExpanded: true,
            isDense: true,
            iconSize: 20,
            elevation: 8,
            dropdownColor: Theme.of(context).cardColor,
            style: Theme.of(context).textTheme.bodyMedium,
            items: items
                .map((i) => DropdownMenuItem(value: i, child: Text(i)))
                .toList(),
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }

  // Styled dropdown matching the modern UI requirements
  Widget _styledDropdown({
    required String label,
    required List<String> items,
    required String value,
    required ValueChanged<String?> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(12),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          items: items
              .map(
                (i) => DropdownMenuItem(
                  value: i,
                  child: Text(i, style: GoogleFonts.poppins(fontSize: 13)),
                ),
              )
              .toList(),
          onChanged: onChanged,
          icon: const Icon(Icons.expand_more, size: 20),
          style: GoogleFonts.poppins(color: Colors.black87),
        ),
      ),
    );
  }
}
