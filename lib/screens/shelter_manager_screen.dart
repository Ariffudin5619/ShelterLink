import 'package:flutter/material.dart';
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drc/utils/app_snackbar.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../widgets/shelter_card.dart';
import 'map_picker_screen.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:typed_data';
import '../utils/file_image_helper.dart' as file_helper;
import 'package:firebase_storage/firebase_storage.dart';
import '../widgets/needs_modal.dart';
import '../services/role_service.dart';
import '../data/malaysia_regions.dart';

class ShelterManagerScreen extends StatefulWidget {
  const ShelterManagerScreen({super.key});

  @override
  State<ShelterManagerScreen> createState() => _ShelterManagerScreenState();
}

class _ShelterManagerScreenState extends State<ShelterManagerScreen> {
  final CollectionReference<Map<String, dynamic>> _mapColl = FirebaseFirestore
      .instance
      .collection('shelters');

  bool _checkingRole = true;
  bool _isLocating = false;
  String _searchName = '';
  String _searchState = '';
  String _searchDistrict = '';
  // Local optimistic overrides for shelter status (shelterId -> isOnline)
  final Map<String, bool> _optimisticStatus = {};

  @override
  void initState() {
    super.initState();
    _validateRole();
  }

  Future<void> _validateRole() async {
    setState(() => _checkingRole = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        if (mounted) {
          await showDialog<void>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('Access Denied'),
              content: const Text(
                'You must sign in to access the Shelter Manager dashboard.',
              ),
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
        return;
      }
      final isManager = await RoleService.isShelterManager(user);
      if (!isManager) {
        if (mounted) {
          await showDialog<void>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('Access Denied'),
              content: const Text(
                'You do not have permission to manage shelters.',
              ),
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
      // ignore
    } finally {
      if (mounted) setState(() => _checkingRole = false);
    }
  }

  Future<Uint8List?> _pickImage({
    ImageSource source = ImageSource.gallery,
    double? maxWidth,
    int? imageQuality,
  }) async {
    try {
      final picker = ImagePicker();
      final XFile? xf = await picker.pickImage(
        source: source,
        maxWidth: maxWidth,
        imageQuality: imageQuality,
      );
      if (xf == null) return null;
      return await xf.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  Future<void> _editShelterDoc(String docId, Map<String, dynamic> data) async {
    final nameCtrl = TextEditingController(text: data['name']?.toString() ?? '');
    final addrCtrl = TextEditingController(text: data['address']?.toString() ?? '');
    final imageCtrl = TextEditingController(text: data['image_url']?.toString() ?? data['imageUrl']?.toString() ?? '');
    Uint8List? pickedShelterImageBytes;

    final Map<String, List<Map<String, dynamic>>> localItems = {
      'foods': [],
      'waters': [],
      'others': [],
    };

    int localVolunteers = (data['volunteers'] is int) ? data['volunteers'] as int : 0;
    String localState = data['state']?.toString() ?? data['State']?.toString() ?? '';
    String localDistrict = data['district']?.toString() ?? data['District']?.toString() ?? '';
    double? localLat = (data['location'] != null && data['location']['lat'] != null) ? (data['location']['lat'] as num).toDouble() : null;
    double? localLng = (data['location'] != null && data['location']['lng'] != null) ? (data['location']['lng'] as num).toDouble() : null;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.9,
            child: StatefulBuilder(
              builder: (context, setState) {
                Widget buildLocalItemsPreview(String category) {
                  final list = localItems[category]!;
                  if (list.isEmpty) return const SizedBox.shrink();
                  return Wrap(
                    spacing: 8,
                    children: list
                        .map(
                          (it) => Chip(
                            label: Text('${it['name'] ?? 'Item'}: ${it['quantity'] ?? 0}'),
                          ),
                        )
                        .toList(),
                  );
                }

                return Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Center(
                                child: Container(
                                  width: 48,
                                  height: 4,
                                  margin: const EdgeInsets.only(bottom: 8),
                                  decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                              Text('Edit ${data['name'] ?? docId}', style: Theme.of(context).textTheme.titleLarge),
                              const SizedBox(height: 12),

                              // Shelter Information
                              Card(
                                elevation: 2,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text('Shelter Information', style: Theme.of(context).textTheme.titleMedium),
                                    const SizedBox(height: 8),
                                    TextField(controller: nameCtrl, decoration: InputDecoration(prefixIcon: const Icon(Icons.home), labelText: 'Shelter Name *', filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
                                    const SizedBox(height: 8),
                                    TextField(controller: addrCtrl, maxLines: 3, decoration: InputDecoration(prefixIcon: const Icon(Icons.location_on), labelText: 'Address *', filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
                                  ]),
                                ),
                              ),
                              const SizedBox(height: 12),

                              // Photo
                              Card(
                                elevation: 2,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text('Shelter Photo', style: Theme.of(context).textTheme.titleMedium),
                                    const SizedBox(height: 8),
                                    GestureDetector(
                                      onTap: () async {
                                        final bytes = await _pickImage(source: ImageSource.gallery, maxWidth: 1400.0, imageQuality: 80);
                                        if (bytes != null) setState(() => pickedShelterImageBytes = bytes);
                                      },
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: Container(
                                          height: 140,
                                          width: double.infinity,
                                          color: Colors.grey.shade100,
                                          child: pickedShelterImageBytes == null
                                              ? (imageCtrl.text.isEmpty ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: const [Icon(Icons.cloud_upload, size: 36), SizedBox(height: 8), Text('Tap to upload shelter photo')])) : Image.network(imageCtrl.text, fit: BoxFit.cover))
                                              : Image.memory(pickedShelterImageBytes!, fit: BoxFit.cover, width: double.infinity),
                                        ),
                                      ),
                                    ),
                                  ]),
                                ),
                              ),
                              const SizedBox(height: 12),

                              // Items and volunteers
                              Row(children: [
                                ActionChip(label: const Text('Foods'), avatar: const Icon(Icons.fastfood), onPressed: () async {
                                  await showDialog<void>(context: context, builder: (ctx) => _buildAddItemDialogLocal(ctx, (item) => setState(() => localItems['foods']!.add(item))));
                                }),
                                const SizedBox(width: 8),
                                ActionChip(label: const Text('Waters'), avatar: const Icon(Icons.local_drink), onPressed: () async {
                                  await showDialog<void>(context: context, builder: (ctx) => _buildAddItemDialogLocal(ctx, (item) => setState(() => localItems['waters']!.add(item))));
                                }),
                                const SizedBox(width: 8),
                                ActionChip(label: const Text('Others'), avatar: const Icon(Icons.more_horiz), onPressed: () async {
                                  await showDialog<void>(context: context, builder: (ctx) => _buildAddItemDialogLocal(ctx, (item) => setState(() => localItems['others']!.add(item))));
                                }),
                              ]),
                              const SizedBox(height: 8),
                              buildLocalItemsPreview('foods'),
                              const SizedBox(height: 6),
                              buildLocalItemsPreview('waters'),
                              const SizedBox(height: 6),
                              buildLocalItemsPreview('others'),
                              const SizedBox(height: 12),
                              Row(children: [
                                const Text('Volunteers', style: TextStyle(fontWeight: FontWeight.w600)),
                                const SizedBox(width: 12),
                                IconButton(onPressed: () => setState(() => localVolunteers = localVolunteers > 0 ? localVolunteers - 1 : 0), icon: const Icon(Icons.remove_circle_outline)),
                                Text('$localVolunteers', style: const TextStyle(fontWeight: FontWeight.w600)),
                                IconButton(onPressed: () => setState(() => localVolunteers = localVolunteers + 1), icon: const Icon(Icons.add_circle_outline)),
                              ]),
                              const SizedBox(height: 12),

                              // Map picker
                              SizedBox(
                                height: 160,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Builder(
                                    builder: (ctx) {
                                      final MapController localMapController = MapController();
                                      final initialPos = localLat != null && localLng != null
                                          ? LatLng(localLat!, localLng!)
                                          : LatLng(3.1390, 101.6869);

                                      return Stack(
                                        children: [
                                          FlutterMap(
                                            mapController: localMapController,
                                            options: MapOptions(
                                              initialCenter: initialPos,
                                              initialZoom: localLat != null && localLng != null ? 14.0 : 6.0,
                                              onTap: (tapPos, point) {
                                                setState(() {
                                                  localLat = point.latitude;
                                                  localLng = point.longitude;
                                                });
                                              },
                                            ),
                                            children: [
                                              TileLayer(
                                                urlTemplate: 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                                                subdomains: const ['a', 'b', 'c'],
                                                userAgentPackageName: 'com.WDRC.drc',
                                              ),
                                              if (localLat != null && localLng != null)
                                                MarkerLayer(
                                                  markers: [
                                                    Marker(
                                                      point: LatLng(localLat!, localLng!),
                                                      width: 36,
                                                      height: 36,
                                                      child: const Icon(
                                                        Icons.location_on,
                                                        color: Colors.red,
                                                        size: 32,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                            ],
                                          ),
                                          Positioned(
                                            right: 8,
                                            bottom: 8,
                                            child: FloatingActionButton.small(
                                              heroTag: 'locate_edit_$docId',
                                              onPressed: () async {
                                                try {
                                                  final status = await Permission.locationWhenInUse.request();
                                                  if (!status.isGranted) return;
                                                  final pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
                                                  setState(() {
                                                    localLat = pos.latitude;
                                                    localLng = pos.longitude;
                                                  });
                                                  localMapController.move(LatLng(localLat!, localLng!), 15);
                                                } catch (e) {
                                                  debugPrint('Location acquisition error: $e');
                                                }
                                              },
                                              child: const Icon(Icons.my_location),
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                ),
                              ),

                              const SizedBox(height: 12),
                              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                                const SizedBox(width: 8),
                                ElevatedButton(onPressed: () async {
                                  try {
                                    final docRef = _mapColl.doc(docId);
                                    await docRef.update({
                                      'shelterName': nameCtrl.text,
                                      'address': addrCtrl.text,
                                      'image_url': pickedShelterImageBytes == null ? imageCtrl.text.trim() : imageCtrl.text.trim(),
                                      'volunteers': localVolunteers,
                                      'state': localState,
                                      'State': localState,
                                      'district': localDistrict,
                                      'District': localDistrict,
                                      if (localLat != null && localLng != null) 'location': {'lat': localLat, 'lng': localLng},
                                    });

                                    for (final cat in ['foods', 'waters', 'others']) {
                                      final list = localItems[cat]!;
                                      for (final it in list) {
                                        await docRef.collection(cat).add({'name': it['name'] ?? '', 'details': it['details'] ?? '', 'image_url': it['image_url'] ?? '', 'quantity': it['quantity'] ?? 0, 'createdAt': FieldValue.serverTimestamp()});
                                      }
                                    }

                                    if (mounted) {
                                      Navigator.pop(context);
                                      AppSnackbar.showSuccess(context, 'Shelter updated');
                                    }
                                  } catch (e) {
                                    if (mounted) AppSnackbar.showError(context, 'Failed: $e');
                                  }
                                }, child: const Text('Save'))
                              ])
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Future<void> _showAddShelter() async {
    final nameCtrl = TextEditingController();
    final addrCtrl = TextEditingController();
    final imageCtrl = TextEditingController();
    Uint8List? pickedShelterImageBytes;
    bool isCreating = false;

    final Map<String, List<Map<String, dynamic>>> localItems = {
      'foods': [],
      'waters': [],
      'others': [],
    };

    int localVolunteers = 0;
    String localState = '';
    String localDistrict = '';
    int? localCapacity;
    double? localLat;
    double? localLng;
    // facilities UI removed per design

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.9,
            child: StatefulBuilder(
              builder: (context, setState) {
                Widget buildLocalItemsPreview(String category) {
                  final list = localItems[category]!;
                  if (list.isEmpty) return const SizedBox.shrink();
                  return Wrap(
                    spacing: 8,
                    children: list
                        .map(
                          (it) => Chip(
                            label: Text(
                              '${it['name'] ?? 'Item'}: ${it['quantity'] ?? 0}',
                            ),
                          ),
                        )
                        .toList(),
                  );
                }

                return Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: EdgeInsets.only(
                          bottom: MediaQuery.of(context).viewInsets.bottom,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Center(
                                child: Container(
                                  width: 48,
                                  height: 4,
                                  margin: const EdgeInsets.only(bottom: 8),
                                  decoration: BoxDecoration(
                                    color: Colors.grey[300],
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                              ),
                              Text(
                                'Add Shelter',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 12),

                              // Card: Shelter Information
                              Card(
                                elevation: 2,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Shelter Information',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleMedium,
                                      ),
                                      const SizedBox(height: 8),
                                      TextField(
                                        controller: nameCtrl,
                                        decoration: InputDecoration(
                                          prefixIcon: const Icon(Icons.home),
                                          labelText: 'Shelter Name *',
                                          filled: true,
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      TextField(
                                        controller: addrCtrl,
                                        maxLines: 3,
                                        decoration: InputDecoration(
                                          prefixIcon: const Icon(
                                            Icons.location_on,
                                          ),
                                          labelText: 'Address *',
                                          filled: true,
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),

                              // Card: Photo Upload
                              Card(
                                elevation: 2,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Shelter Photo',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleMedium,
                                      ),
                                      const SizedBox(height: 8),
                                      GestureDetector(
                                        onTap: () async {
                                          final bytes = await _pickImage(
                                            source: ImageSource.gallery,
                                            maxWidth: 1400.0,
                                            imageQuality: 80,
                                          );
                                          if (bytes != null)
                                            setState(
                                              () => pickedShelterImageBytes =
                                                  bytes,
                                            );
                                        },
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          child: Container(
                                            height: 140,
                                            width: double.infinity,
                                            color: Colors.grey.shade100,
                                            child:
                                                pickedShelterImageBytes == null
                                                ? Center(
                                                    child: Column(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: const [
                                                        Icon(
                                                          Icons.cloud_upload,
                                                          size: 36,
                                                        ),
                                                        SizedBox(height: 8),
                                                        Text(
                                                          'Tap to upload shelter photo',
                                                        ),
                                                      ],
                                                    ),
                                                  )
                                                : Image.memory(
                                                    pickedShelterImageBytes!,
                                                    fit: BoxFit.cover,
                                                    width: double.infinity,
                                                  ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          ElevatedButton.icon(
                                            onPressed: () async {
                                              final bytes = await _pickImage(
                                                source: ImageSource.camera,
                                                maxWidth: 1400.0,
                                                imageQuality: 80,
                                              );
                                              if (bytes != null)
                                                setState(
                                                  () =>
                                                      pickedShelterImageBytes =
                                                          bytes,
                                                );
                                            },
                                            icon: const Icon(Icons.camera_alt),
                                            label: const Text('Camera'),
                                          ),
                                          const SizedBox(width: 12),
                                          ElevatedButton.icon(
                                            onPressed: () async {
                                              final bytes = await _pickImage(
                                                source: ImageSource.gallery,
                                                maxWidth: 1400.0,
                                                imageQuality: 80,
                                              );
                                              if (bytes != null)
                                                setState(
                                                  () =>
                                                      pickedShelterImageBytes =
                                                          bytes,
                                                );
                                            },
                                            icon: const Icon(
                                              Icons.photo_library,
                                            ),
                                            label: const Text('Gallery'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),

                              // Card: Location & Details
                              Card(
                                elevation: 2,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Location Details',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.titleMedium,
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          Expanded(
                                            child:
                                                DropdownButtonFormField<String>(
                                                  isExpanded: true,
                                                  value: localState.isEmpty
                                                      ? null
                                                      : localState,
                                                  decoration: InputDecoration(
                                                    labelText: 'State *',
                                                    filled: true,
                                                    border: OutlineInputBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            8,
                                                          ),
                                                    ),
                                                  ),
                                                  items: malaysiaRegions.keys
                                                      .map(
                                                        (s) => DropdownMenuItem(
                                                          value: s,
                                                          child: Text(s),
                                                        ),
                                                      )
                                                      .toList(),
                                                  onChanged: (v) =>
                                                      setState(() {
                                                        localState = v ?? '';
                                                        localDistrict = '';
                                                      }),
                                                ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: DropdownButtonFormField<String>(
                                              isExpanded: true,
                                              value: localDistrict.isEmpty
                                                  ? null
                                                  : localDistrict,
                                              decoration: InputDecoration(
                                                labelText: 'District *',
                                                filled: true,
                                                border: OutlineInputBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                              ),
                                              items:
                                                  (localState.isEmpty
                                                          ? <String>[]
                                                          : malaysiaRegions[localState] ??
                                                                [])
                                                      .map(
                                                        (d) => DropdownMenuItem(
                                                          value: d,
                                                          child: Text(d),
                                                        ),
                                                      )
                                                      .toList(),
                                              onChanged: (v) => setState(
                                                () => localDistrict = v ?? '',
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      TextField(
                                        keyboardType: TextInputType.number,
                                        decoration: InputDecoration(
                                          labelText: 'Capacity *',
                                          filled: true,
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          hintText: 'e.g. 100',
                                        ),
                                        onChanged: (v) => setState(
                                          () => localCapacity = int.tryParse(v),
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      Row(
                                        children: [
                                          const Text(
                                            'Volunteers',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          IconButton(
                                            onPressed: () => setState(
                                              () => localVolunteers =
                                                  localVolunteers > 0
                                                  ? localVolunteers - 1
                                                  : 0,
                                            ),
                                            icon: const Icon(
                                              Icons.remove_circle_outline,
                                            ),
                                          ),
                                          Text(
                                            '$localVolunteers',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          IconButton(
                                            onPressed: () => setState(
                                              () => localVolunteers =
                                                  localVolunteers + 1,
                                            ),
                                            icon: const Icon(
                                              Icons.add_circle_outline,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),

                              // Card: Map
                              Card(
                                elevation: 2,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            'Shelter Location',
                                            style: Theme.of(
                                              context,
                                            ).textTheme.titleMedium,
                                          ),
                                          ElevatedButton.icon(
                                            onPressed: () async {
                                              setState(
                                                () => _isLocating = true,
                                              );
                                              try {
                                                final status = await Permission
                                                    .locationWhenInUse
                                                    .request();
                                                if (!status.isGranted) return;
                                                final pos =
                                                    await Geolocator.getCurrentPosition(
                                                      desiredAccuracy:
                                                          LocationAccuracy.high,
                                                    );
                                                setState(() {
                                                  localLat = pos.latitude;
                                                  localLng = pos.longitude;
                                                });
                                              } catch (e) {
                                                debugPrint(
                                                  'Location acquisition error: $e',
                                                );
                                              } finally {
                                                setState(
                                                  () => _isLocating = false,
                                                );
                                              }
                                            },
                                            icon: const Icon(Icons.my_location),
                                            label: const Text(
                                              'Use Current Location',
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      SizedBox(
                                        height: 240,
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          child: FlutterMap(
                                            mapController: MapController(),
                                            options: MapOptions(
                                                initialCenter: localLat != null && localLng != null ? LatLng(localLat!, localLng!) : LatLng(3.1390, 101.6869),
                                                initialZoom: localLat != null && localLng != null ? 14.0 : 6.0,
                                              onTap: (tapPos, point) =>
                                                  setState(() {
                                                    localLat = point.latitude;
                                                    localLng = point.longitude;
                                                  }),
                                            ),
                                            children: [
                                              TileLayer(
                                                urlTemplate:
                                                    'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                                                subdomains: const [
                                                  'a',
                                                  'b',
                                                  'c',
                                                ],
                                                userAgentPackageName:
                                                    'com.WDRC.drc',
                                              ),
                                              if (localLat != null &&
                                                  localLng != null)
                                                MarkerLayer(
                                                  markers: [
                                                    Marker(
                                                      point: LatLng(
                                                        localLat!,
                                                        localLng!,
                                                      ),
                                                      width: 36,
                                                      height: 36,
                                                      child: const Icon(
                                                        Icons.location_on,
                                                        color: Colors.red,
                                                        size: 32,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      if (localLat != null && localLng != null)
                                        Text(
                                          'Latitude: ${localLat!.toStringAsFixed(6)}  Longitude: ${localLng!.toStringAsFixed(6)}',
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),

                              // existing local items preview (kept)
                              buildLocalItemsPreview('foods'),
                              const SizedBox(height: 6),
                              buildLocalItemsPreview('waters'),
                              const SizedBox(height: 6),
                              buildLocalItemsPreview('others'),
                              const SizedBox(height: 12),
                            ],
                          ),
                        ),
                      ),
                    ),

                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(vertical: 14),
                                child: Text('Cancel'),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () async {
                                if (nameCtrl.text.trim().isEmpty) {
                                  AppSnackbar.showError(
                                    context,
                                    'Shelter name is required',
                                  );
                                  return;
                                }
                                if (addrCtrl.text.trim().isEmpty) {
                                  AppSnackbar.showError(
                                    context,
                                    'Address is required',
                                  );
                                  return;
                                }
                                if (localState.isEmpty ||
                                    localDistrict.isEmpty) {
                                  AppSnackbar.showError(
                                    context,
                                    'State and district are required',
                                  );
                                  return;
                                }
                                if (localCapacity == null ||
                                    localCapacity! <= 0) {
                                  AppSnackbar.showError(
                                    context,
                                    'Capacity must be a positive number',
                                  );
                                  return;
                                }
                                if (pickedShelterImageBytes == null &&
                                    imageCtrl.text.trim().isEmpty) {
                                  AppSnackbar.showError(
                                    context,
                                    'Please provide a shelter photo or image URL',
                                  );
                                  return;
                                }
                                if (localLat == null || localLng == null) {
                                  AppSnackbar.showError(
                                    context,
                                    'Please select shelter location',
                                  );
                                  return;
                                }

                                setState(() => isCreating = true);
                                try {
                                  final docRef = await _mapColl.add({
                                    'shelterName': nameCtrl.text.isEmpty
                                        ? 'New Shelter'
                                        : nameCtrl.text.trim(),
                                    'address': addrCtrl.text.trim(),
                                    'state': localState,
                                    'district': localDistrict,
                                    'capacity': localCapacity ?? 0,
                                    'occupancy': 0,
                                    'volunteers': localVolunteers,
                                    'status': 'online',
                                    'shelterStatus': 'online',
                                    'isActive': true,
                                    // facilities intentionally omitted (UI removed)
                                    'image_url': await (() async {
                                      if (pickedShelterImageBytes != null) {
                                        try {
                                          final storage =
                                              FirebaseStorage.instance;
                                          final base = DateTime.now()
                                              .millisecondsSinceEpoch;
                                          final ref = storage.ref().child(
                                            'shelter_images/$base.jpg',
                                          );
                                          final upload = await ref.putData(
                                            pickedShelterImageBytes!,
                                            SettableMetadata(
                                              contentType: 'image/jpeg',
                                            ),
                                          );
                                          return await upload.ref
                                              .getDownloadURL();
                                        } catch (_) {
                                          return imageCtrl.text.trim();
                                        }
                                      }
                                      return imageCtrl.text.trim();
                                    })(),
                                    if (localLat != null && localLng != null)
                                      'location': {
                                        'lat': localLat,
                                        'lng': localLng,
                                      },
                                    'createdAt': FieldValue.serverTimestamp(),
                                    'updatedAt': FieldValue.serverTimestamp(),
                                    'lastUpdated': FieldValue.serverTimestamp(),
                                  });

                                  for (final cat in [
                                    'foods',
                                    'waters',
                                    'others',
                                  ]) {
                                    final list = localItems[cat]!;
                                    for (final it in list) {
                                      await docRef.collection(cat).add({
                                        'name': it['name'] ?? '',
                                        'details': it['details'] ?? '',
                                        'image_url': it['image_url'] ?? '',
                                        'quantity': it['quantity'] ?? 0,
                                        'createdAt':
                                            FieldValue.serverTimestamp(),
                                      });
                                    }
                                  }

                                  if (mounted) Navigator.pop(context);
                                } catch (e) {
                                  if (mounted)
                                    AppSnackbar.showError(
                                      context,
                                      'Failed to create: $e',
                                    );
                                } finally {
                                  setState(() => isCreating = false);
                                }
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                child: isCreating
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Text('Create Shelter'),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Future<void> _showAddNeedDialog(
    String docId,
    Map<String, dynamic> data,
  ) async {
    final nameCtrl = TextEditingController();
    final countCtrl = TextEditingController(text: '1');
    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Add Need'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Item'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: countCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Count (optional)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final item = nameCtrl.text.trim();
                if (item.isEmpty) return;
                final cnt = int.tryParse(countCtrl.text.trim()) ?? 1;
                try {
                  final docRef = _mapColl.doc(docId);
                  final snap = await docRef.get();
                  final existing = <String, dynamic>{};
                  if (snap.exists) {
                    final raw = snap.data()?['needs'];
                    if (raw is Map)
                      existing.addAll(Map<String, dynamic>.from(raw));
                  }
                  existing[item] = (existing[item] is num)
                      ? (existing[item] as num).toInt() + cnt
                      : cnt;
                  await docRef.update({'needs': existing});
                  if (mounted) Navigator.pop(context);
                  if (mounted) AppSnackbar.showSuccess(context, 'Need added');
                } catch (e) {
                  if (mounted)
                    AppSnackbar.showError(context, 'Failed to add need: $e');
                }
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }

  AlertDialog _buildAddItemDialogLocal(
    BuildContext ctx,
    void Function(Map<String, dynamic>) onSave,
  ) {
    final nameCtrl = TextEditingController();
    final detailsCtrl = TextEditingController();
    Uint8List? pickedImagePath;
    int qty = 1;
    return AlertDialog(
      title: const Text('Add Item'),
      content: StatefulBuilder(
        builder: (context, setState) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: detailsCtrl,
              decoration: const InputDecoration(
                labelText: 'Details (optional)',
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                ElevatedButton.icon(
                  onPressed: () async {
                    final bytes = await _pickImage(
                      maxWidth: 1200.0,
                      imageQuality: 80,
                    );
                    if (bytes != null) setState(() => pickedImagePath = bytes);
                  },
                  icon: const Icon(Icons.photo_library),
                  label: const Text('Pick Image'),
                ),
                const SizedBox(width: 8),
                if (pickedImagePath != null) const Text('Selected'),
              ],
            ),
            if (pickedImagePath != null) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 80,
                child: Image.memory(pickedImagePath!, fit: BoxFit.cover),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('Quantity:'),
                IconButton(
                  onPressed: () => setState(() => qty = qty > 0 ? qty - 1 : 0),
                  icon: const Icon(Icons.remove),
                ),
                Text('$qty'),
                IconButton(
                  onPressed: () => setState(() => qty = qty + 1),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () async {
            String imgUrl = '';
            if (pickedImagePath != null) {
              try {
                final storage = FirebaseStorage.instance;
                final base = DateTime.now().millisecondsSinceEpoch;
                final ref = storage.ref().child(
                  'shelter_images/items_$base.jpg',
                );
                final upload = await ref.putData(
                  pickedImagePath!,
                  SettableMetadata(contentType: 'image/jpeg'),
                );
                imgUrl = await upload.ref.getDownloadURL();
              } catch (_) {
                imgUrl = '';
              }
            }
            final item = {
              'name': nameCtrl.text.trim(),
              'details': detailsCtrl.text.trim(),
              'image_url': imgUrl,
              'quantity': qty,
            };
            onSave(item);
            Navigator.of(ctx).pop();
          },
          child: const Text('Add'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Shelter Management (JKM / NGO)')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Manage Shelters',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            const SizedBox(height: 8),
            // (Removed visible online/offline legend per UI-only change request)
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.06),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: 'Search by shelter name',
                      filled: true,
                      fillColor: Colors.grey.shade50,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 12,
                      ),
                    ),
                    onChanged: (v) => setState(() => _searchName = v),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          value: _searchState.isEmpty ? null : _searchState,
                          decoration: InputDecoration(
                            labelText: 'State',
                            filled: true,
                            fillColor: Colors.grey.shade50,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                            isDense: true,
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text('All States'),
                            ),
                            ...malaysiaRegions.keys.map(
                              (s) => DropdownMenuItem(value: s, child: Text(s)),
                            ),
                          ],
                          onChanged: (v) => setState(() {
                            _searchState = v ?? '';
                            _searchDistrict = '';
                          }),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          value: _searchDistrict.isEmpty
                              ? null
                              : _searchDistrict,
                          decoration: InputDecoration(
                            labelText: 'District',
                            filled: true,
                            fillColor: Colors.grey.shade50,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                            isDense: true,
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text('All Districts'),
                            ),
                            ...(_searchState.isEmpty
                                    ? <String>[]
                                    : malaysiaRegions[_searchState] ?? [])
                                .map(
                                  (d) => DropdownMenuItem(
                                    value: d,
                                    child: Text(d),
                                  ),
                                )
                                .toList(),
                          ],
                          onChanged: (v) =>
                              setState(() => _searchDistrict = v ?? ''),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _mapColl
                    .orderBy('createdAt', descending: true)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError)
                    return Center(child: Text('Error: ${snapshot.error}'));
                  if (snapshot.connectionState == ConnectionState.waiting)
                    return const Center(child: CircularProgressIndicator());
                  final docs = snapshot.data?.docs ?? [];
                  final filteredDocs = docs.where((dSnap) {
                    final data = dSnap.data();
                    final name =
                        (data['shelterName'] ??
                                data['sheltername'] ??
                                data['name'] ??
                                data['Name'] ??
                                '')
                            .toString()
                            .toLowerCase();
                    if ((data['shelterName'] == null ||
                            (data['shelterName'] as String).isEmpty) &&
                        (data['name'] != null)) {
                      FirebaseFirestore.instance
                          .collection('shelters')
                          .doc(dSnap.id)
                          .update({
                            'shelterName': data['name'],
                            'name': FieldValue.delete(),
                          })
                          .catchError((_) {});
                    }
                    final state = (data['state'] ?? data['State'] ?? '')
                        .toString();
                    final district =
                        (data['district'] ?? data['District'] ?? '').toString();
                    if (_searchName.isNotEmpty &&
                        !name.contains(_searchName.toLowerCase()))
                      return false;
                    if (_searchState.isNotEmpty &&
                        _searchState.toLowerCase() != state.toLowerCase())
                      return false;
                    if (_searchDistrict.isNotEmpty &&
                        _searchDistrict.toLowerCase() != district.toLowerCase())
                      return false;
                    return true;
                  }).toList();

                  final total = docs.length;
                  final visible = filteredDocs.length;
                  if (filteredDocs.isEmpty) {
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.home_outlined, size: 48, color: Colors.grey),
                        const SizedBox(height: 8),
                        Text('No shelters match'),
                        const SizedBox(height: 8),
                      ],
                    );
                  }

                  return ListView.separated(
                    itemCount: filteredDocs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, idx) {
                      final d = filteredDocs[idx];
                      final data = d.data();
                      final s = Shelter(
                        id: d.id,
                        name:
                            (data['shelterName'] ??
                                    data['sheltername'] ??
                                    data['name'] ??
                                    data['Name'] ??
                                    d.id)
                                .toString(),
                        address:
                            (data['address'] ??
                                    data['Address'] ??
                                    data['district'] ??
                                    '')
                                .toString(),
                        imageUrl:
                            (data['image_url'] ??
                                    data['imageUrl'] ??
                                    data['image'])
                                ?.toString(),
                        resources: (data['resources'] is Map)
                            ? Map<String, int>.fromEntries(
                                (data['resources'] as Map).entries.map(
                                  (e) => MapEntry(
                                    e.key.toString(),
                                    int.tryParse(e.value.toString()) ?? 0,
                                  ),
                                ),
                              )
                            : <String, int>{},
                      );

                      return InkWell(
                        onTap: () => Navigator.pushNamed(
                          context,
                          '/shelter_detail',
                          arguments: d.id,
                        ),
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.05),
                                blurRadius: 6,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Hero(
                                tag: 'shelter-${s.id}',
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child:
                                      s.imageUrl != null &&
                                          s.imageUrl!.isNotEmpty
                                      ? (s.imageUrl!.startsWith('http')
                                            ? Image.network(
                                                s.imageUrl!,
                                                width: 72,
                                                height: 72,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, __, ___) =>
                                                    Container(
                                                      width: 72,
                                                      height: 72,
                                                      color:
                                                          Colors.grey.shade100,
                                                    ),
                                              )
                                            : (() {
                                                final bytes = file_helper
                                                    .readFileBytesSync(
                                                      s.imageUrl!,
                                                    );
                                                if (bytes != null)
                                                  return Image.memory(
                                                    bytes,
                                                    width: 72,
                                                    height: 72,
                                                    fit: BoxFit.cover,
                                                  );
                                                return Container(
                                                  width: 72,
                                                  height: 72,
                                                  color: Colors.grey.shade100,
                                                );
                                              })())
                                      : Container(
                                          width: 72,
                                          height: 72,
                                          color: Colors.grey.shade100,
                                        ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            s.name,
                                            style: Theme.of(
                                              context,
                                            ).textTheme.titleMedium,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Capacity: ${s.resources['Capacity'] ?? s.resources['Beds'] ?? '-'}',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              StreamBuilder<
                                DocumentSnapshot<Map<String, dynamic>>
                              >(
                                stream: FirebaseFirestore.instance
                                    .collection('shelters')
                                    .doc(d.id)
                                    .snapshots(),
                                builder: (context, sd) {
                                  final docData = sd.data?.data() ?? {};
                                  final shelterStatusStr =
                                      (docData['shelterStatus'] ??
                                              docData['status'] ??
                                              (docData['isActive'] == false
                                                  ? 'offline'
                                                  : 'online'))
                                          .toString()
                                          .toLowerCase();
                                  final originalIsOnline = shelterStatusStr == 'online';
                                  final displayedIsOnline = _optimisticStatus.containsKey(d.id)
                                      ? _optimisticStatus[d.id]!
                                      : originalIsOnline;

                                  return Switch(
                                    value: displayedIsOnline,
                                    activeColor: Colors.green,
                                    inactiveThumbColor: Colors.grey,
                                    onChanged: (v) async {
                                      // confirmation when disabling
                                      if (!v) {
                                        final confirm = await showDialog<bool>(
                                          context: context,
                                          builder: (c) => AlertDialog(
                                            title: const Text('Disable Shelter?'),
                                            content: const Text(
                                              'This shelter will no longer be visible to the public and will be removed from the Public Portal map. Continue?',
                                            ),
                                            actions: [
                                              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                                              ElevatedButton(onPressed: () => Navigator.pop(c, true), child: const Text('Disable')),
                                            ],
                                          ),
                                        );
                                        if (confirm != true) return;
                                      }

                                      // Optimistic UI: apply immediately
                                      final previous = displayedIsOnline;
                                      setState(() => _optimisticStatus[d.id] = v);

                                      final docRef = FirebaseFirestore.instance.collection('shelters').doc(d.id);
                                      try {
                                        final shelterDoc = await docRef.get();
                                        final authorized = await RoleService.canManageShelter(FirebaseAuth.instance.currentUser, shelterDoc as DocumentSnapshot<Map<String, dynamic>>);
                                        if (!authorized) {
                                          if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Permission denied')));
                                          setState(() => _optimisticStatus.remove(d.id));
                                          return;
                                        }

                                        await docRef.update({
                                          'shelterStatus': v ? 'online' : 'offline',
                                          'status': v ? 'online' : 'offline',
                                          'isActive': v ? true : false,
                                          'updatedAt': FieldValue.serverTimestamp(),
                                        });

                                        debugPrint('Shelter ${d.id} update to ${v ? 'ONLINE' : 'OFFLINE'} completed');
                                      } catch (e) {
                                        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to update shelter status. Please try again.')));
                                        // revert optimistic state
                                        setState(() => _optimisticStatus[d.id] = previous);
                                      }
                                    },
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddShelter,
        icon: const Icon(Icons.add),
        label: const Text('Add Shelter'),
      ),
    );
  }
}
