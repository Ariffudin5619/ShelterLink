import '../utils/file_image_helper.dart' as file_helper;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:drc/utils/app_snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/skeletonizer.dart';
import '../widgets/need_card.dart';
import '../services/role_service.dart';
import 'shelter_needs_page.dart';
import 'shelter_resources_page.dart';
// shelter_occupants_page import removed (not used in this screen)
import 'family_registration_screen.dart';
import 'occupant_search_page.dart';
import 'occupant_public_search_page.dart';
import '../services/family_service.dart';
// need model and needs service imports removed; shelter needs are handled in ShelterTabSection

// Global color palette used across the shelter detail UI
const Color kPrimaryBlue = Color(0xFF1565C0);
const Color kPrimaryBlueDark = Color(0xFF0D47A1);
const Color kSuccessGreen = Color(0xFF2E7D32);
const Color kWarningOrange = Color(0xFFEF6C00);
const Color kErrorRed = Color(0xFFD32F2F);
const Color kSurfaceWhite = Color(0xFFFFFFFF);
const Color kPageBg = Color(0xFFF5F7FA);

class ShelterDetailScreen extends StatefulWidget {
  const ShelterDetailScreen({super.key});

  @override
  State<ShelterDetailScreen> createState() => _ShelterDetailScreenState();
}

class _ShelterDetailScreenState extends State<ShelterDetailScreen> {
  bool _expanded = false;
  bool _isLoading = false;
  bool _openRegistrationRequested = false;
  bool _handledPostLogin = false;
  int _selectedTab = 0;

  // Occupant data is not fetched on this page; view occupants navigates to OccupantSearchPage.

  // Occupant data is not fetched on this page; view occupants navigates to OccupantSearchPage.

  @override
  Widget build(BuildContext context) {
    final args = ModalRoute.of(context)!.settings.arguments;
    String? idArg;
    String? passedName;
    if (args is String) {
      idArg = args;
    } else if (args is Map) {
      idArg = (args['shelterId'] ?? args['id'])?.toString();
      passedName = (args['shelterName'] ?? args['name'])?.toString();
    }

    return Scaffold(
      backgroundColor: kPageBg,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(88),
        child: AppBar(
          elevation: 0,
          flexibleSpace: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [kPrimaryBlue, kPrimaryBlueDark],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          title: Text(
            'Shelter Detail',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          ),
          backgroundColor: Colors.transparent,
        ),
      ),
      body: Skeletonizer(
        enabled: _isLoading,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: idArg == null
              ? const Center(child: Text('No shelter selected'))
              : FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                  future: _fetchShelterDoc(idArg),
                  builder: (context, snap) {
                    if (snap.connectionState == ConnectionState.waiting)
                      return const Center(child: CircularProgressIndicator());
                    if (snap.hasError)
                      return Center(child: Text('Error: ${snap.error}'));
                    final doc = snap.data;
                    if (doc == null || !doc.exists)
                      return const Center(child: Text('Shelter not found'));

                    final data = doc.data() ?? {};
                    final name =
                        (data['shelterName'] ??
                                data['sheltername'] ??
                                data['name'] ??
                                data['Name'] ??
                                idArg)
                            .toString();
                    // migrate legacy 'name' -> 'shelterName' if needed
                    if ((data['shelterName'] == null ||
                            (data['shelterName'] as String).isEmpty) &&
                        (data['name'] != null)) {
                      FirebaseFirestore.instance
                          .collection('shelters')
                          .doc(doc.id)
                          .update({
                            'shelterName': data['name'],
                            'name': FieldValue.delete(),
                          })
                          .catchError((_) {});
                    }
                    final imageUrl =
                        (data['image_url'] ??
                                data['imageUrl'] ??
                                data['image'] ??
                                '')
                            .toString();
                    final address = (data['address'] ?? data['Address'] ?? '')
                        .toString();
                    final state = (data['state'] ?? data['State'] ?? '')
                        .toString();
                    final district =
                        (data['district'] ?? data['District'] ?? '').toString();
                    final postalCode =
                        (data['postalCode'] ??
                                data['postal_code'] ??
                                data['postcode'] ??
                                data['postal'] ??
                                data['zip'] ??
                                '')
                            .toString();

                    // Read location strictly from nested `location` map (lat/lng)
                    final location = (data['location'] is Map<String, dynamic>)
                        ? Map<String, dynamic>.from(data['location'] as Map)
                        : null;
                    final lat = (location != null)
                        ? (location['lat'] as num?)?.toDouble()
                        : null;
                    final lon = (location != null)
                        ? (location['lng'] as num?)?.toDouble()
                        : null;
                    debugPrint(
                      'Shelter doc: id=${doc.id} name=$name location=$location lat=$lat lng=$lon',
                    );

                    final resources = <String, int>{};
                    final bedsVal = data['Beds'] ?? data['beds'];
                    final capacityVal = data['Capacity'] ?? data['capacity'];
                    final occVal =
                        data['occupancy'] ??
                        data['occupied'] ??
                        data['Occupancy'];
                    if (bedsVal != null)
                      resources['Beds'] = bedsVal is int
                          ? bedsVal
                          : int.tryParse(bedsVal.toString()) ?? 0;
                    if (capacityVal != null)
                      resources['Capacity'] = capacityVal is int
                          ? capacityVal
                          : int.tryParse(capacityVal.toString()) ?? 0;
                    final occupancy = occVal is int
                        ? occVal
                        : (occVal is String ? int.tryParse(occVal) : null);
                    final capacity = resources['Capacity'] ?? 0;
                    final status =
                        (data['shelterStatus'] ??
                                data['status'] ??
                                (data['isActive'] == false
                                    ? 'offline'
                                    : 'online') ??
                                'online')
                            .toString();

                    // Handle post-login redirect flags
                    if (args is Map && !_handledPostLogin) {
                      _handledPostLogin = true;
                      // If user just logged in and has active registration elsewhere
                      if (args['alreadyRegisteredAfterLogin'] == true) {
                        WidgetsBinding.instance.addPostFrameCallback((_) async {
                          if (!mounted) return;
                          final familySvc = FamilyService();
                          // Prefer shelter id passed in args or find it
                          String? foundShelterId = args['foundShelterId']
                              ?.toString();
                          if (foundShelterId == null) {
                            final f = await familySvc
                                .findActiveRegistrationForCurrentUser();
                            foundShelterId = f?['shelterId'];
                          }
                          if (!mounted) return;
                          showDialog<void>(
                            context: context,
                            builder: (c) => AlertDialog(
                              title: const Text(
                                'You are already checked in to a shelter.',
                              ),
                              content: const Text(
                                'You must exit your current shelter before registering to another shelter.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(c),
                                  child: const Text('Cancel'),
                                ),
                                TextButton(
                                  onPressed: () {
                                    Navigator.pop(c);
                                    if (foundShelterId != null)
                                      Navigator.pushReplacementNamed(
                                        context,
                                        '/shelter_detail',
                                        arguments: {
                                          'shelterId': foundShelterId,
                                        },
                                      );
                                  },
                                  child: const Text('View Current Shelter'),
                                ),
                              ],
                            ),
                          );
                        });
                      } else if (args['openRegistration'] == true &&
                          !_openRegistrationRequested) {
                        _openRegistrationRequested = true;
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!mounted) return;
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => FamilyRegistrationScreen(
                                shelterId: idArg!,
                                shelterName: name,
                                capacity: capacity ?? 0,
                                occupancy: occupancy ?? 0,
                              ),
                            ),
                          );
                        });
                      }
                    }

                    return SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Hero banner (with status badge top-right)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Stack(
                              children: [
                                SizedBox(
                                  height: 220,
                                  width: double.infinity,
                                  child: imageUrl.isNotEmpty
                                      ? (imageUrl.startsWith('http')
                                            ? Image.network(
                                                imageUrl,
                                                fit: BoxFit.cover,
                                              )
                                            : (() {
                                                final bytes = file_helper
                                                    .readFileBytesSync(
                                                      imageUrl,
                                                    );
                                                if (bytes != null)
                                                  return Image.memory(
                                                    bytes,
                                                    fit: BoxFit.cover,
                                                  );
                                                return Container(
                                                  color: kPrimaryBlue,
                                                );
                                              })())
                                      : Container(color: kPrimaryBlue),
                                ),
                                Positioned.fill(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [
                                          Colors.black.withOpacity(0.35),
                                          Colors.transparent,
                                        ],
                                        begin: Alignment.bottomCenter,
                                        end: Alignment.topCenter,
                                      ),
                                    ),
                                  ),
                                ),
                                // Title bottom-left
                                Positioned(
                                  left: 16,
                                  bottom: 16,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        name,
                                        style: GoogleFonts.poppins(
                                          color: Colors.white,
                                          fontSize: 22,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.location_on,
                                            size: 14,
                                            color: Colors.white70,
                                          ),
                                          const SizedBox(width: 6),
                                          SizedBox(
                                            width: 220,
                                            child: Text(
                                              address,
                                              style: GoogleFonts.poppins(
                                                color: Colors.white70,
                                                fontSize: 12,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                // Status pill top-right
                                Positioned(
                                  top: 12,
                                  right: 12,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          (status.toLowerCase() == 'online' ||
                                              status.toLowerCase() == 'true')
                                          ? kSuccessGreen
                                          : kErrorRed,
                                      borderRadius: BorderRadius.circular(20),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Colors.black12,
                                          blurRadius: 12,
                                          offset: Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.circle,
                                          size: 10,
                                          color: Colors.white,
                                        ),
                                        const SizedBox(width: 8),
                                        // Display the actual status string from the DB
                                        Text(
                                          status.toString().toUpperCase(),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ).animate().fadeIn(duration: 360.ms),

                          const SizedBox(height: 16),

                          // Address Card + Directions (location card replaces inline map preview)
                          Card(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            elevation: 2,
                            child: Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Location',
                                    style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    address.isNotEmpty
                                        ? address
                                        : 'No address available',
                                    style: const TextStyle(fontSize: 14),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    [
                                      if (district.isNotEmpty) district,
                                      if (state.isNotEmpty) state,
                                      if (postalCode.isNotEmpty) postalCode,
                                    ].join(', '),
                                    style: const TextStyle(
                                      color: Colors.black54,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      FilledButton.icon(
                                        onPressed: (lat != null && lon != null)
                                            ? () => _openGoogleMaps(lat!, lon!)
                                            : null,
                                        icon: const Icon(Icons.directions),
                                        label: const Text('Get Directions'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const SizedBox(height: 16),

                          // Offline notice
                          if (status.toString().toLowerCase() == 'offline')
                            Container(
                              margin: const EdgeInsets.symmetric(
                                horizontal: 4.0,
                              ),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.red.shade600,
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black12,
                                    blurRadius: 8,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: const [
                                  Icon(Icons.info_outline, color: Colors.white),
                                  SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'This shelter is currently offline.',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                          // Occupancy Summary Card
                          Container(
                            margin: const EdgeInsets.symmetric(horizontal: 4.0),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              color: Theme.of(context).colorScheme.surface,
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black12,
                                  blurRadius: 12,
                                  offset: Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(24.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Occupancy Summary',
                                    style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Builder(
                                    builder: (c) {
                                      final capVal = capacity ?? 0;
                                      final occ = occupancy ?? 0;
                                      final pct = capVal > 0
                                          ? (occ / capVal) * 100
                                          : 0.0;
                                      final pctColor = pct >= 90
                                          ? kErrorRed
                                          : (pct >= 60
                                                ? kWarningOrange
                                                : kSuccessGreen);
                                      return Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          LinearProgressIndicator(
                                            value: capVal > 0
                                                ? (occ / capVal)
                                                : 0.0,
                                            color: pctColor,
                                            backgroundColor:
                                                Colors.grey.shade200,
                                            minHeight: 12,
                                          ),
                                          const SizedBox(height: 12),
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Text(
                                                '$occ / $capVal occupants',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              Text(
                                                'Occupancy Rate: ${pct.toStringAsFixed(0)}%',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            'Available: ${capVal - occ}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const SizedBox(height: 16),

                          // Action cards for managers (compact 2x2 grid)
                          FutureBuilder<bool>(
                            future: RoleService.canManageShelter(
                              FirebaseAuth.instance.currentUser,
                              doc,
                            ),
                            builder: (context, rSnap) {
                              final canManage = rSnap.data == true;
                              if (!canManage) return const SizedBox.shrink();
                              // Responsive action cards: use a Wrap so each card sizes to its content
                              return LayoutBuilder(
                                builder: (context, constraints) {
                                  final spacing = 12.0;
                                  final cols = constraints.maxWidth > 600
                                      ? 2
                                      : 1;
                                  final itemWidth =
                                      (constraints.maxWidth -
                                          (cols - 1) * spacing) /
                                      cols;

                                  Widget wrapCard(Widget card) =>
                                      SizedBox(width: itemWidth, child: card);

                                  return Wrap(
                                    spacing: spacing,
                                    runSpacing: spacing,
                                    children: [
                                      wrapCard(
                                        _ActionCard(
                                          title: 'Edit Shelter',
                                          description:
                                              'Update shelter details and media',
                                          icon: Icons.edit,
                                          color: kPrimaryBlue,
                                          onTap: () async {
                                            if (!await RoleService.ensureAuthorizedForShelter(
                                              context,
                                              doc,
                                            ))
                                              return;
                                            Navigator.pushNamed(
                                              context,
                                              '/shelter_form',
                                              arguments: {'shelterId': idArg},
                                            );
                                          },
                                        ),
                                      ),
                                      wrapCard(
                                        _ActionCard(
                                          title: 'Manage Donations',
                                          description:
                                              'View and track donation items',
                                          icon: Icons.card_giftcard,
                                          color: kWarningOrange,
                                          onTap: () async {
                                            if (!await RoleService.ensureAuthorizedForShelter(
                                              context,
                                              doc,
                                            ))
                                              return;
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    ShelterNeedsPage(
                                                      shelterId:
                                                          idArg ?? doc.id,
                                                      shelterName: name,
                                                    ),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                      wrapCard(
                                        _ActionCard(
                                          title: 'Manage Resources',
                                          description:
                                              'Inventory and supplies management',
                                          icon: Icons.inventory_2,
                                          color: kSuccessGreen,
                                          onTap: () async {
                                            if (!await RoleService.ensureAuthorizedForShelter(
                                              context,
                                              doc,
                                            ))
                                              return;
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    ShelterResourcesPage(
                                                      shelterId:
                                                          idArg ?? doc.id,
                                                      shelterName: name,
                                                    ),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                      wrapCard(
                                        _ActionCard(
                                          title: 'View Occupants',
                                          description:
                                              'See registered occupants and details',
                                          icon: Icons.people,
                                          color: kPrimaryBlueDark,
                                          onTap: () {
                                            if (idArg != null)
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (_) =>
                                                      OccupantSearchPage(
                                                        shelterId: idArg!,
                                                        shelterName: name,
                                                      ),
                                                ),
                                              );
                                          },
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              );
                            },
                          ),

                          const SizedBox(height: 12),

                          // Registration button (public)
                          FutureBuilder<bool>(
                            future: RoleService.canManageShelter(
                              FirebaseAuth.instance.currentUser,
                              doc,
                            ),
                            builder: (context, rSnap) {
                              final canManage = rSnap.data == true;
                              if (canManage) return const SizedBox.shrink();
                              final capVal = (capacity ?? 0);
                              final occVal = (occupancy ?? 0);
                              final isFull = capVal > 0 && occVal >= capVal;
                              final uid =
                                  FirebaseAuth.instance.currentUser?.uid;
                              final familySvc = FamilyService();

                              // stream to detect if current user has an active registration in this shelter
                              final regStream = (uid != null && idArg != null)
                                  ? FirebaseFirestore.instance
                                        .collection('shelters')
                                        .doc(idArg)
                                        .collection('families')
                                        .where('registeredBy', isEqualTo: uid)
                                        .where('status', isEqualTo: 'active')
                                        .limit(1)
                                        .snapshots()
                                  : Stream<
                                      QuerySnapshot<Map<String, dynamic>>
                                    >.empty();

                              return StreamBuilder<
                                QuerySnapshot<Map<String, dynamic>>
                              >(
                                stream: regStream,
                                builder: (ctx, regSnap) {
                                  final isRegisteredHere =
                                      regSnap.hasData &&
                                      regSnap.data!.docs.isNotEmpty;

                                  return Container(
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 4.0,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12),
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.surface,
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Colors.black12,
                                          blurRadius: 12,
                                          offset: Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(24.0),
                                      child: Center(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            // badge
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  isRegisteredHere
                                                      ? Icons.check_circle
                                                      : Icons.pause_circle,
                                                  color: isRegisteredHere
                                                      ? Colors.green
                                                      : Colors.grey,
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  isRegisteredHere
                                                      ? '✓ Registered in this shelter'
                                                      : 'Not registered',
                                                  style: TextStyle(
                                                    color: isRegisteredHere
                                                        ? Colors.green
                                                        : Colors.grey,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 8),

                                            // Determine global registration state (registered elsewhere?)
                                            FutureBuilder<bool>(
                                              future: familySvc
                                                  .hasActiveRegistrationAnywhere(),
                                              builder: (ctx2, otherSnap) {
                                                final hasOther =
                                                    otherSnap.data == true;

                                                if (isRegisteredHere) {
                                                  return ElevatedButton.icon(
                                                    icon: const Icon(
                                                      Icons.exit_to_app,
                                                    ),
                                                    label: const Text(
                                                      'Exit Shelter',
                                                    ),
                                                    onPressed: () async {
                                                      final confirm = await showDialog<bool>(
                                                        context: context,
                                                        builder: (c) => AlertDialog(
                                                          title: const Text(
                                                            'Leave Shelter?',
                                                          ),
                                                          content: const Text(
                                                            'You and all registered family members will be removed from the shelter occupancy list.',
                                                          ),
                                                          actions: [
                                                            TextButton(
                                                              onPressed: () =>
                                                                  Navigator.pop(
                                                                    c,
                                                                    false,
                                                                  ),
                                                              child: const Text(
                                                                'Cancel',
                                                              ),
                                                            ),
                                                            ElevatedButton(
                                                              style: ElevatedButton.styleFrom(
                                                                backgroundColor:
                                                                    Colors.red,
                                                              ),
                                                              onPressed: () =>
                                                                  Navigator.pop(
                                                                    c,
                                                                    true,
                                                                  ),
                                                              child: const Text(
                                                                'Exit Shelter',
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      );
                                                      if (confirm == true) {
                                                        try {
                                                          await familySvc
                                                              .exitFamilyInShelter(
                                                                idArg!,
                                                              );
                                                          if (mounted)
                                                            AppSnackbar.showSuccess(context, 'You have exited the shelter');
                                                        } catch (e) {
                                                          if (mounted)
                                                            AppSnackbar.showError(context, 'Exit failed: $e');
                                                        }
                                                      }
                                                    },
                                                    style:
                                                        ElevatedButton.styleFrom(
                                                          backgroundColor:
                                                              Colors.red,
                                                        ),
                                                  );
                                                }

                                                if (hasOther) {
                                                  return Column(
                                                    children: [
                                                      const Padding(
                                                        padding:
                                                            EdgeInsets.only(
                                                              top: 6,
                                                            ),
                                                      ),
                                                      ElevatedButton.icon(
                                                        icon: const Icon(
                                                          Icons.block,
                                                        ),
                                                        label: const Text(
                                                          'Already Registered',
                                                        ),
                                                        onPressed: null,
                                                        style:
                                                            ElevatedButton.styleFrom(
                                                              backgroundColor:
                                                                  Colors.grey,
                                                            ),
                                                      ),
                                                    ],
                                                  );
                                                }

                                                // Not registered anywhere: show Register button
                                                return ElevatedButton.icon(
                                                  icon: const Icon(
                                                    Icons.how_to_reg,
                                                  ),
                                                  label: Text(
                                                    isFull
                                                        ? 'Full'
                                                        : 'Register To Shelter',
                                                  ),
                                                  onPressed:
                                                      (idArg == null ||
                                                          isFull ||
                                                          status
                                                                  .toString()
                                                                  .toLowerCase() ==
                                                              'offline')
                                                      ? null
                                                      : () async {
                                                          final currentUser =
                                                              FirebaseAuth
                                                                  .instance
                                                                  .currentUser;
                                                          if (currentUser ==
                                                              null) {
                                                            if (mounted) AppSnackbar.showWarning(context, 'Please sign in before registering to a shelter.');
                                                            Navigator.pushNamed(
                                                              context,
                                                              '/login',
                                                              arguments: {
                                                                'afterLogin': {
                                                                  'action':
                                                                      'register',
                                                                  'shelterId':
                                                                      idArg,
                                                                  'shelterName':
                                                                      name,
                                                                },
                                                              },
                                                            );
                                                            return;
                                                          }

                                                          try {
                                                            final stillHas =
                                                                await familySvc
                                                                    .hasActiveRegistrationAnywhere();
                                                            if (stillHas) {
                                                              if (!mounted)
                                                                return;
                                                              final found =
                                                                  await familySvc
                                                                      .findActiveRegistrationForCurrentUser();
                                                              showDialog<void>(
                                                                context:
                                                                    context,
                                                                builder: (c) => AlertDialog(
                                                                  title: const Text(
                                                                    'You are already checked in to a shelter.',
                                                                  ),
                                                                  content:
                                                                      const Text(
                                                                        'You must exit your current shelter before registering to another shelter.',
                                                                      ),
                                                                  actions: [
                                                                    TextButton(
                                                                      onPressed: () =>
                                                                          Navigator.pop(
                                                                            c,
                                                                          ),
                                                                      child: const Text(
                                                                        'Cancel',
                                                                      ),
                                                                    ),
                                                                    TextButton(
                                                                      onPressed: () {
                                                                        Navigator.pop(
                                                                          c,
                                                                        );
                                                                        if (found !=
                                                                                null &&
                                                                            found['shelterId'] !=
                                                                                null)
                                                                          Navigator.pushReplacementNamed(
                                                                            context,
                                                                            '/shelter_detail',
                                                                            arguments: {
                                                                              'shelterId': found['shelterId'],
                                                                            },
                                                                          );
                                                                      },
                                                                      child: const Text(
                                                                        'View Current Shelter',
                                                                      ),
                                                                    ),
                                                                  ],
                                                                ),
                                                              );
                                                              return;
                                                            }
                                                          } catch (_) {}

                                                          if (idArg == null)
                                                            return;
                                                          Navigator.push(
                                                            context,
                                                            MaterialPageRoute(
                                                              builder: (_) =>
                                                                  FamilyRegistrationScreen(
                                                                    shelterId:
                                                                        idArg!,
                                                                    shelterName:
                                                                        name,
                                                                    capacity:
                                                                        capacity ??
                                                                        0,
                                                                    occupancy:
                                                                        occupancy ??
                                                                        0,
                                                                  ),
                                                            ),
                                                          );
                                                        },
                                                );
                                              },
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              );
                            },
                          ),

                          const SizedBox(height: 12),

                          // Tab section: local, cached, and kept alive to avoid full page rebuilds
                          ShelterTabSection(
                            key: PageStorageKey(
                              'shelter_tabs_${idArg ?? 'unknown'}',
                            ),
                            shelterId: idArg!,
                            shelterDoc: doc!,
                          ),

                          const SizedBox(height: 16),

                          // Occupants summary: separate elevated card with View button
                          Container(
                            margin: const EdgeInsets.symmetric(horizontal: 4.0),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              color: Theme.of(context).colorScheme.surface,
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black12,
                                  blurRadius: 12,
                                  offset: Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(24.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Occupants',
                                    style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${occupancy ?? 0} occupants',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  SizedBox(
                                    width: double.infinity,
                                    child: FilledButton(
                                      onPressed: () {
                                        if (idArg != null)
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  OccupantPublicSearchPage(
                                                    shelterId: idArg!,
                                                    shelterName: name,
                                                  ),
                                            ),
                                          );
                                      },
                                      child: const Text('Search Occupants'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // Inline map preview removed; use external Google Maps via "Get Directions".
                          const SizedBox(height: 12),

                          // Description
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              color: Theme.of(context).colorScheme.surface,
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black12,
                                  blurRadius: 8,
                                  offset: Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Description',
                                  style: GoogleFonts.poppins(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(data['description']?.toString() ?? ''),
                                const SizedBox(height: 8),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton.icon(
                                    onPressed: () =>
                                        setState(() => _expanded = !_expanded),
                                    icon: Icon(
                                      _expanded
                                          ? Icons.expand_less
                                          : Icons.expand_more,
                                    ),
                                    label: Text(
                                      _expanded ? 'Show less' : 'More details',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          // Delete action at bottom
                          const SizedBox(height: 8),
                          FutureBuilder<bool>(
                            future: RoleService.canManageShelter(
                              FirebaseAuth.instance.currentUser,
                              doc,
                            ),
                            builder: (ctx, roleSnap) {
                              final canManage = roleSnap.data == true;
                              if (!canManage) return const SizedBox.shrink();
                              return Center(
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.redAccent,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  onPressed: () async {
                                    final confirm = await showDialog<bool>(
                                      context: context,
                                      builder: (c) => AlertDialog(
                                        title: const Text('Delete Shelter'),
                                        content: const Text(
                                          'Are you sure you want to permanently delete this shelter? This action cannot be undone.',
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(c, false),
                                            child: const Text('Cancel'),
                                          ),
                                          ElevatedButton(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: Colors.redAccent,
                                            ),
                                            onPressed: () =>
                                                Navigator.pop(c, true),
                                            child: const Text('Delete'),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (confirm == true) {
                                      try {
                                        await FirebaseFirestore.instance
                                            .collection('shelters')
                                            .doc(idArg)
                                            .delete();
                                        if (mounted) {
                                          AppSnackbar.showSuccess(context, 'Shelter deleted');
                                          Navigator.of(context).pop();
                                        }
                                      } catch (e) {
                                        if (mounted) AppSnackbar.showError(context, 'Delete failed: $e');
                                      }
                                    }
                                  },
                                  icon: const Icon(Icons.delete),
                                  label: const Text('Delete Shelter'),
                                ),
                              );
                            },
                          ),

                          const SizedBox(height: 24),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }

  Future<DocumentSnapshot<Map<String, dynamic>>> _fetchShelterDoc(
    String id,
  ) async {
    final s = await FirebaseFirestore.instance
        .collection('shelters')
        .doc(id)
        .get();
    if (s.exists) return s;
    // fallback to legacy collection name
    final m = await FirebaseFirestore.instance.collection('Map').doc(id).get();
    return m;
  }

  Widget _smallStat(BuildContext context, String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 4),
        Text(
          value,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }

  Widget _resourceChip(
    String label,
    String? shelterId,
    String category, {
    bool volunteers = false,
  }) {
    if (shelterId == null || shelterId.isEmpty) {
      return ChoiceChip(label: Text(label), selected: false, onSelected: null);
    }
    return ChoiceChip(
      label: Text(label),
      selected: false,
      onSelected: (_) {
        if (volunteers) {
          FirebaseFirestore.instance
              .collection('shelters')
              .doc(shelterId)
              .get()
              .then(
                (doc) => _showVolunteersDialogForDoc(
                  doc as DocumentSnapshot<Map<String, dynamic>>,
                ),
              );
        } else {
          _showResourceList(shelterId, category, label);
        }
      },
    );
  }

  void _showResourceList(String shelterId, String category, String title) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ResourceListScreen(
          shelterId: shelterId,
          category: category,
          title: title,
        ),
      ),
    );
  }

  void _locateOnMap(double lat, double lon) {
    AppSnackbar.showInfo(context, 'Centering map...');
  }

  Future<void> _openMaps(double lat, double lon) async {
    final candidates = [
      Uri.parse('google.navigation:q=$lat,$lon'),
      Uri.parse('geo:$lat,$lon?q=$lat,$lon'),
      Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lon'),
    ];
    for (final uri in candidates) {
      try {
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
          return;
        }
      } catch (_) {}
    }
    AppSnackbar.showError(context, 'Could not open maps');
  }

  Future<void> _openGoogleMaps(double lat, double lon) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=${lat.toString()},${lon.toString()}',
    );
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      }
    } catch (_) {}
    AppSnackbar.showError(context, 'Could not open Google Maps');
  }

  Future<int> _fetchVolunteersCountForDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) async {
    try {
      final data = doc.data();
      if (data != null && data.containsKey('volunteers')) {
        final v = data['volunteers'];
        if (v is int) return v;
        if (v is String) return int.tryParse(v) ?? 0;
        if (v is num) return v.toInt();
      }
      final coll = await doc.reference.collection('volunteers').get();
      return coll.size;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _showVolunteersDialogForDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) async {
    int current = await _fetchVolunteersCountForDoc(doc);
    final data = doc.data();
    final managerId = (data != null && data.containsKey('managerId'))
        ? (data['managerId'] as String?)
        : null;
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    final role = await RoleService.fetchRole(FirebaseAuth.instance.currentUser);
    final isManager =
        (role.toLowerCase() == 'shelter_manager') ||
        (currentUid != null && managerId != null && currentUid == managerId);

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          bool saving = false;
          int localCount = current;
          return AlertDialog(
            title: const Text('Volunteers'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Current volunteers: $localCount'),
                const SizedBox(height: 12),
                if (isManager)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        onPressed: () => setState(
                          () =>
                              localCount = localCount > 0 ? localCount - 1 : 0,
                        ),
                        icon: const Icon(Icons.remove),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '$localCount',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        onPressed: () =>
                            setState(() => localCount = localCount + 1),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Close'),
              ),
              if (isManager)
                ElevatedButton(
                  onPressed: saving
                      ? null
                      : () async {
                          setState(() => saving = true);
                          try {
                            await doc.reference.update({
                              'volunteers': localCount,
                            });
                            if (mounted) {
                              Navigator.of(ctx).pop();
                              AppSnackbar.showSuccess(context, 'Volunteers updated');
                            }
                          } catch (e) {
                            if (mounted) AppSnackbar.showError(context, 'Failed to update: $e');
                          } finally {
                            setState(() => saving = false);
                          }
                        },
                  child: const Text('Save'),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _registerToShelter(
    String shelterId,
    String shelterName,
    int capacity,
    int occupancy,
  ) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (context.mounted) {
        Navigator.pushNamed(context, '/login');
      }
      return;
    }
    final shelterRef = FirebaseFirestore.instance
        .collection('shelters')
        .doc(shelterId);
    try {
      await FirebaseFirestore.instance.runTransaction((tx) async {
        final snap = await tx.get(shelterRef);
        if (!snap.exists) throw Exception('Shelter not found');
        final s = snap.data()!;
        final status = (s['shelterStatus'] ?? s['isActive'] ?? 'online')
            .toString();
        if (status != 'online')
          throw Exception('Shelter is not accepting registrations');
        final cap = s['capacity'] is int
            ? s['capacity'] as int
            : (s['Capacity'] is int ? s['Capacity'] as int : null);
        final occ = s['occupancy'] is int
            ? s['occupancy'] as int
            : (s['occupied'] is int ? s['occupied'] as int : 0);
        if (cap != null && occ >= cap) throw Exception('Shelter is full');

        final occRef = shelterRef.collection('occupants').doc(user.uid);
        final occDoc = await tx.get(occRef);
        if (occDoc.exists) throw Exception('You are already registered');

        tx.set(occRef, {
          'userId': user.uid,
          'fullName': user.displayName ?? '',
          'email': user.email ?? '',
          'phoneNumber': user.phoneNumber ?? '',
          'registrationDate': FieldValue.serverTimestamp(),
        });

        tx.update(shelterRef, {'occupancy': (occ ?? 0) + 1});
      });
      if (context.mounted) AppSnackbar.showSuccess(context, 'Registered to $shelterName');
    } catch (e) {
      if (context.mounted) AppSnackbar.showError(context, 'Registration failed: ${e.toString()}');
    }
  }
}

class ResourceListScreen extends StatelessWidget {
  final String shelterId;
  final String category;
  final String title;

  const ResourceListScreen({
    super.key,
    required this.shelterId,
    required this.category,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    final stream = FirebaseFirestore.instance
        .collection('shelters')
        .doc(shelterId)
        .collection('resources')
        .where('category', isEqualTo: category)
        .orderBy('name')
        .snapshots();
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: stream,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Error: ${snap.error}'));
          if (!snap.hasData)
            return const Center(child: CircularProgressIndicator());
          final docs = snap.data!.docs;
          final count = docs.length;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '$title Resources ($count)',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(),
                  ],
                ),
              ),
              Expanded(
                child: docs.isEmpty
                    ? Center(
                        child: Card(
                          margin: const EdgeInsets.symmetric(horizontal: 24),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.inventory_2,
                                  size: 42,
                                  color: Colors.grey,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'No $title Resources',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'This shelter has not added any $title supplies yet.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.grey[700]),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: docs.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, i) {
                          final d = docs[i].data();
                          final name = (d['name'] ?? d['item_name'] ?? '')
                              .toString();
                          final qty = d['quantity']?.toString() ?? '';
                          final unit = d['unit']?.toString() ?? '';
                          final updated = d['updatedAt'] is Timestamp
                              ? (d['updatedAt'] as Timestamp).toDate().toLocal()
                              : null;
                          final category = d['category']?.toString() ?? '';
                          final docId = docs[i].id;
                          Color badgeColor = Colors.grey;
                          switch (category.toLowerCase()) {
                            case 'food':
                              badgeColor = Colors.orange;
                              break;
                            case 'water':
                              badgeColor = Colors.blue;
                              break;
                            case 'medical':
                              badgeColor = Colors.red;
                              break;
                            default:
                              badgeColor = Colors.grey;
                              break;
                          }
                          return Card(
                            elevation: 2,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            clipBehavior: Clip.hardEdge,
                            child: ListTile(
                              contentPadding: const EdgeInsets.all(12),
                              leading: Container(
                                width: 56,
                                height: 56,
                                decoration: BoxDecoration(
                                  color: Colors.grey.shade100,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Center(
                                  child: Text(
                                    category.isNotEmpty ? category[0] : '?',
                                  ),
                                ),
                              ),
                              title: Text(
                                name.isNotEmpty ? name : 'Item $docId',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 4),
                                  Text(
                                    '$qty ${unit}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      Chip(
                                        backgroundColor: badgeColor,
                                        label: Text(
                                          category,
                                          style: const TextStyle(
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      if (updated != null)
                                        Text(
                                          'Updated ${timeAgo(updated)}',
                                          style: TextStyle(
                                            color: Colors.grey[600],
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                              onTap: () {},
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class ShelterNeedsInline extends StatelessWidget {
  final String shelterId;
  final DocumentSnapshot<Map<String, dynamic>> shelterDoc;

  const ShelterNeedsInline({
    Key? key,
    required this.shelterId,
    required this.shelterDoc,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('shelters')
          .doc(shelterId)
          .collection('needs')
          .orderBy('lastUpdated', descending: true)
          .limit(6)
          .snapshots(),
      builder: (ctx, snap) {
        if (snap.hasError) return Text('Error: ${snap.error}');
        if (!snap.hasData)
          return const Center(child: CircularProgressIndicator());
        final docs = snap.data!.docs;
        // Debug logs
        print('Shelter ID: $shelterId');
        print('Needs found: ${docs.length}');
        print(docs.map((d) => d.data()).toList());
        if (docs.isEmpty)
          return const Center(child: Text('No donation requests'));
        final items = docs.map((d) => {...d.data(), '__id': d.id}).toList();
        // Sort by priority: High > Medium > Low
        int rank(Map<String, dynamic> m) {
          final p = (m['priorityLevel'] ?? m['priority'] ?? 'low')
              .toString()
              .toLowerCase();
          if (p == 'high') return 0;
          if (p == 'medium') return 1;
          return 2;
        }

        items.sort((a, b) => rank(a).compareTo(rank(b)));
        return ListView.separated(
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(height: 6),
          itemBuilder: (context, i) {
            final m = items[i];
            final title =
                (m['itemName'] ??
                        m['item'] ??
                        m['title'] ??
                        m['name'] ??
                        'Untitled Request')
                    .toString();
            final category = (m['category'] ?? 'Unspecified').toString();
            final needed = (m['quantityNeeded'] ?? m['targetQuantity']) is int
                ? (m['quantityNeeded'] ?? m['targetQuantity']) as int
                : int.tryParse(
                        (m['quantityNeeded'] ?? m['targetQuantity'])
                                ?.toString() ??
                            '',
                      ) ??
                      0;
            final received =
                (m['quantityReceived'] ?? m['currentQuantity']) is int
                ? (m['quantityReceived'] ?? m['currentQuantity']) as int
                : int.tryParse(
                        (m['quantityReceived'] ?? m['currentQuantity'])
                                ?.toString() ??
                            '',
                      ) ??
                      0;
            final unit = (m['unit'] ?? '').toString();
            final priority = (m['priorityLevel'] ?? m['priority'] ?? 'low')
                .toString();
            return NeedCard(
              id: m['__id']?.toString() ?? '',
              title: title,
              category: category,
              priority: priority,
              quantityNeeded: needed,
              quantityReceived: received,
              unit: unit.isNotEmpty ? unit : 'pcs',
              description: (m['description'] ?? m['desc'])?.toString() ?? '',
            );
          },
        );
      },
    );
  }
}

class ShelterTabSection extends StatefulWidget {
  final String shelterId;
  final DocumentSnapshot<Map<String, dynamic>> shelterDoc;

  const ShelterTabSection({
    Key? key,
    required this.shelterId,
    required this.shelterDoc,
  }) : super(key: key);

  @override
  State<ShelterTabSection> createState() => _ShelterTabSectionState();
}

class _ShelterTabSectionState extends State<ShelterTabSection>
    with AutomaticKeepAliveClientMixin {
  int _selectedIndex = 0;
  bool _loading = true;
  List<Map<String, dynamic>> _allResources = [];
  List<Map<String, dynamic>> _allNeeds = [];
  final ScrollController _innerScroll = ScrollController();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadOnce();
  }

  Future<void> _loadOnce() async {
    try {
      final resFut = FirebaseFirestore.instance
          .collection('shelters')
          .doc(widget.shelterId)
          .collection('resources')
          .get();
      final needsFut = FirebaseFirestore.instance
          .collection('shelters')
          .doc(widget.shelterId)
          .collection('needs')
          .get();

      final results = await Future.wait([resFut, needsFut]);
      final resSnap = results[0] as QuerySnapshot<Map<String, dynamic>>;
      final needsSnap = results[1] as QuerySnapshot<Map<String, dynamic>>;

      _allResources = resSnap.docs
          .map((d) => {...d.data(), '__id': d.id})
          .toList();
      _allNeeds = needsSnap.docs
          .map((d) => {...d.data(), '__id': d.id})
          .toList();
    } catch (e) {
      // ignore errors for now; UI will show empty state
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> _filterResources(String category) {
    return _allResources
        .where(
          (r) =>
              (r['category'] ?? '').toString().toLowerCase() ==
              category.toLowerCase(),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final labels = ['Needs', 'Food', 'Water', 'Medical', 'Others'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: List.generate(labels.length, (i) {
              final selected = _selectedIndex == i;
              return Padding(
                padding: const EdgeInsets.only(right: 8.0),
                child: ChoiceChip(
                  label: Text(
                    labels[i],
                    style: TextStyle(
                      color: selected ? Colors.white : kPrimaryBlue,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  selected: selected,
                  onSelected: (_) => setState(() => _selectedIndex = i),
                  selectedColor: kPrimaryBlue,
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: kPrimaryBlue),
                ),
              );
            }),
          ),
        ),

        const SizedBox(height: 12),

        Container(
          margin: const EdgeInsets.symmetric(horizontal: 4.0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: Theme.of(context).colorScheme.surface,
            boxShadow: const [
              BoxShadow(
                color: Colors.black12,
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: SizedBox(
              height: 260,
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: IndexedStack(
                        // key changes do not recreate inner lists; IndexedStack keeps children alive
                        index: _selectedIndex,
                        children: [
                          // Needs
                          _NeedsList(
                            key: const PageStorageKey('needs_list'),
                            needs: _allNeeds,
                            controller: _innerScroll,
                          ),
                          // Food
                          _ResourcesList(
                            key: const PageStorageKey('food_list'),
                            items: _filterResources('food'),
                            controller: _innerScroll,
                          ),
                          // Water
                          _ResourcesList(
                            key: const PageStorageKey('water_list'),
                            items: _filterResources('water'),
                            controller: _innerScroll,
                          ),
                          // Medical
                          _ResourcesList(
                            key: const PageStorageKey('medical_list'),
                            items: _filterResources('medical'),
                            controller: _innerScroll,
                          ),
                          // Others
                          _ResourcesList(
                            key: const PageStorageKey('other_list'),
                            items: _allResources.where((r) {
                              final c = (r['category'] ?? '')
                                  .toString()
                                  .toLowerCase();
                              return c != 'food' &&
                                  c != 'water' &&
                                  c != 'medical';
                            }).toList(),
                            controller: _innerScroll,
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _NeedsList extends StatelessWidget {
  final List<Map<String, dynamic>> needs;
  final ScrollController controller;

  const _NeedsList({Key? key, required this.needs, required this.controller})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (needs.isEmpty) return const Center(child: Text('No donation requests'));
    final items = needs.map((m) => {...m}).toList();
    // Sort by priority
    int rank(Map<String, dynamic> m) {
      final p = (m['priorityLevel'] ?? m['priority'] ?? 'low')
          .toString()
          .toLowerCase();
      if (p == 'high') return 0;
      if (p == 'medium') return 1;
      return 2;
    }

    items.sort((a, b) => rank(a).compareTo(rank(b)));
    return ListView.separated(
      controller: controller,
      itemCount: needs.length,
      padding: EdgeInsets.zero,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (context, i) {
        final m = items[i];
        final title =
            (m['itemName'] ??
                    m['item'] ??
                    m['title'] ??
                    m['name'] ??
                    'Untitled Request')
                .toString();
        final category = (m['category'] ?? 'Unspecified').toString();
        final needed = (m['quantityNeeded'] ?? m['targetQuantity']) is int
            ? (m['quantityNeeded'] ?? m['targetQuantity']) as int
            : int.tryParse(
                    (m['quantityNeeded'] ?? m['targetQuantity'])?.toString() ??
                        '',
                  ) ??
                  0;
        final received = (m['quantityReceived'] ?? m['currentQuantity']) is int
            ? (m['quantityReceived'] ?? m['currentQuantity']) as int
            : int.tryParse(
                    (m['quantityReceived'] ?? m['currentQuantity'])
                            ?.toString() ??
                        '',
                  ) ??
                  0;
        final unit = (m['unit'] ?? '').toString();
        final priority = (m['priorityLevel'] ?? m['priority'] ?? 'low')
            .toString();
        Color pColor = Colors.green;
        String pLabel = 'Low';
        if (priority == 'high') {
          pColor = Colors.red;
          pLabel = 'High';
        } else if (priority == 'medium') {
          pColor = Colors.orange;
          pLabel = 'Medium';
        }
        return NeedCard(
          id: m['__id']?.toString() ?? '',
          title: title,
          category: category,
          priority: priority,
          quantityNeeded: needed,
          quantityReceived: received,
          unit: unit.isNotEmpty ? unit : 'pcs',
          description: (m['description'] ?? m['desc'])?.toString() ?? '',
        );
      },
    );
  }
}

class _ResourcesList extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  final ScrollController controller;

  const _ResourcesList({
    Key? key,
    required this.items,
    required this.controller,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return Center(child: Text('No resources'));
    return ListView.separated(
      controller: controller,
      padding: EdgeInsets.zero,
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (context, i) {
        final d = items[i];
        final name = (d['name'] ?? d['item_name'] ?? '').toString();
        final qty = d['quantity']?.toString() ?? '';
        final unit = d['unit']?.toString() ?? '';
        final category = d['category']?.toString() ?? '';
        Color badgeColor = Colors.grey;
        switch (category.toLowerCase()) {
          case 'food':
            badgeColor = Colors.orange;
            break;
          case 'water':
            badgeColor = Colors.blue;
            break;
          case 'medical':
            badgeColor = Colors.red;
            break;
          default:
            badgeColor = Colors.grey;
            break;
        }
        return Card(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          child: ListTile(
            contentPadding: EdgeInsets.all(8),
            leading: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Text(category.isNotEmpty ? category[0] : '?'),
              ),
            ),
            title: Text(
              name.isNotEmpty ? name : 'Item',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text('$qty $unit'),
            trailing: Chip(
              backgroundColor: badgeColor,
              label: Text(
                category,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ActionCard extends StatefulWidget {
  final String title;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final String? description;

  const _ActionCard({
    required this.title,
    required this.icon,
    required this.color,
    required this.onTap,
    this.description,
  });

  @override
  State<_ActionCard> createState() => _ActionCardState();
}

class _ActionCardState extends State<_ActionCard> {
  bool _hovered = false;
  bool _pressed = false;

  void _setHovered(bool v) {
    if (_hovered == v) return;
    setState(() => _hovered = v);
  }

  void _setPressed(bool v) {
    if (_pressed == v) return;
    setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final scale = _pressed ? 0.98 : (_hovered ? 1.02 : 1.0);
    final shadow = _pressed
        ? [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ]
        : [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 9,
              offset: const Offset(0, 4),
            ),
          ];

    return MouseRegion(
      onEnter: (_) => _setHovered(true),
      onExit: (_) => _setHovered(false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        transform: Matrix4.identity()..scale(scale, scale),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          boxShadow: shadow,
        ),
        child: Material(
          // Use a clean white card surface for action buttons to increase contrast
          color: Colors.white,
          elevation: 2,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: widget.onTap,
            onHighlightChanged: _setPressed,
            overlayColor: MaterialStateProperty.resolveWith((states) {
              if (states.contains(MaterialState.pressed))
                return widget.color.withOpacity(0.08);
              if (states.contains(MaterialState.hovered))
                return widget.color.withOpacity(0.04);
              return null;
            }),
            splashFactory: InkRipple.splashFactory,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 120),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 14,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(widget.icon, color: widget.color, size: 32),
                    const SizedBox(height: 10),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.title,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (widget.description != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              widget.description!,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.black54,
                                fontSize: 12,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String timeAgo(DateTime dt) {
  final diff = DateTime.now().difference(dt);
  if (diff.inDays >= 1) return '${diff.inDays}d ago';
  if (diff.inHours >= 1) return '${diff.inHours}h ago';
  if (diff.inMinutes >= 1) return '${diff.inMinutes}m ago';
  return 'just now';
}

// Inline map preview removed per redesign: open external Google Maps only.
