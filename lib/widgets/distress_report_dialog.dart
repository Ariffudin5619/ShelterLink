import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:drc/utils/app_snackbar.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../services/location_service.dart';
import '../data/malaysia_regions.dart';

const double _kMapZoom = 12.0;

class DistressReportDialog extends StatefulWidget {
  const DistressReportDialog({super.key});

  @override
  State<DistressReportDialog> createState() => _DistressReportDialogState();
}

class _DistressReportDialogState extends State<DistressReportDialog> {
  final formKey = GlobalKey<FormState>();
  final MapController _mapController = MapController();
  static const double _mapZoom = 12.0;

  // controllers to allow pre-filling values
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _detailsCtrl = TextEditingController();

  String? _selectedState;
  String? _selectedDistrict;

  String name = '';
  String email = '';
  String phone = '';
  String details = '';
  LatLng? userLocation;
  String? address;
  bool addressLoading = false;
  Map<String, String>? addressComponents;

  bool locating = false;
  bool submitting = false;
  bool userLoading = false; // fetching profile
  bool emailVerified = false;

  final List<_SelectedImage> _images = [];

  // uses shared malaysiaRegions from lib/data/malaysia_regions.dart

  Future<void> _determineAndLocate() async {
    setState(() => locating = true);
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      setState(() => locating = false);
      if (mounted) AppSnackbar.showError(context, 'Location services are disabled.');
      return;
    }
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied)
      permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      setState(() => locating = false);
      if (mounted) AppSnackbar.showError(context, 'Location permission denied.');
      return;
    }
    try {
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      setState(() {
        userLocation = LatLng(pos.latitude, pos.longitude);
        locating = false;
      });
      // resolve address
      _resolveAddressFor(userLocation!);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          _mapController.move(userLocation!, _mapZoom);
        } catch (_) {}
      });
    } catch (e) {
      setState(() => locating = false);
      if (mounted) AppSnackbar.showError(context, 'Failed to get location: $e');
    }
  }

  Future<void> _onMapTap(LatLng point) async {
    setState(() => userLocation = point);
    _resolveAddressFor(point);
  }

  Future<void> _resolveAddressFor(LatLng point) async {
    setState(() {
      addressLoading = true;
      address = null;
    });
    final comps = await LocationService.getPlacemarkComponents(
      point.latitude,
      point.longitude,
    );
    if (mounted) {
      if (comps == null) {
        setState(() {
          address = 'Address unavailable';
          addressLoading = false;
        });
      } else {
        addressComponents = comps;
        final parts = <String>[];
        if ((comps['name'] ?? '').isNotEmpty) parts.add(comps['name']!);
        if ((comps['street'] ?? '').isNotEmpty) parts.add(comps['street']!);
        if ((comps['subLocality'] ?? '').isNotEmpty)
          parts.add(comps['subLocality']!);
        if ((comps['locality'] ?? '').isNotEmpty) parts.add(comps['locality']!);
        if ((comps['administrativeArea'] ?? '').isNotEmpty)
          parts.add(comps['administrativeArea']!);
        if ((comps['country'] ?? '').isNotEmpty) parts.add(comps['country']!);
        setState(() {
          address = parts.join(', ');
          addressLoading = false;
        });
      }
    }
    debugPrint('Resolved address: $address');
  }

  Future<void> _pickFromGallery() async {
    try {
      final imgs = await ImagePicker().pickMultiImage(imageQuality: 75);
      if (imgs == null || imgs.isEmpty) return;
      for (final f in imgs) {
        try {
          final b = await f.readAsBytes();
          final sel = _SelectedImage(bytes: Uint8List.fromList(b));
          setState(() => _images.add(sel));
          _uploadImage(sel);
        } catch (_) {}
      }
    } catch (e) {
      if (mounted) AppSnackbar.showError(context, 'Pick failed: $e');
    }
  }

  Future<void> _takePhoto() async {
    try {
      final f = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 75,
      );
      if (f == null) return;
      try {
        final b = await f.readAsBytes();
        final sel = _SelectedImage(bytes: Uint8List.fromList(b));
        setState(() => _images.add(sel));
        _uploadImage(sel);
      } catch (_) {}
    } catch (e) {
      if (mounted) AppSnackbar.showError(context, 'Camera failed: $e');
    }
  }

  Future<void> _uploadImage(_SelectedImage sel) async {
    try {
      final storage = FirebaseStorage.instance;
      final base = DateTime.now().millisecondsSinceEpoch;
      final path = 'reports_temp/$base/${UniqueKey().toString()}.jpg';
      final ref = storage.ref().child(path);
      debugPrint('Uploading image to path: $path');
      final uploadTask = ref.putData(
        sel.bytes!,
        SettableMetadata(contentType: 'image/jpeg'),
      );
      final snap = await uploadTask;
      final url = await snap.ref.getDownloadURL();
      debugPrint('Download URL: $url');
      setState(() {
        sel.url = url;
        sel.path = path;
      });
    } catch (_) {
      // ignore
    }
  }

  Future<void> _removeImageAt(int i) async {
    final sel = _images[i];
    setState(() => _images.removeAt(i));
    if (sel.path != null) {
      try {
        await FirebaseStorage.instance.ref().child(sel.path!).delete();
      } catch (_) {}
    }
  }

  Future<void> _showImagePickerOptions() async {
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.photo_camera),
            const SizedBox(width: 8),
            const Text('Add Photos'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Take Photo'),
              onTap: () {
                Navigator.pop(c);
                _takePhoto();
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Choose from Gallery'),
              onTap: () {
                Navigator.pop(c);
                _pickFromGallery();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!(formKey.currentState?.validate() ?? false)) return;
    if (userLocation == null) {
      if (mounted) AppSnackbar.showWarning(context, 'Please pick a location on the map');
      return;
    }
    setState(() => submitting = true);
    try {
      final reports = FirebaseFirestore.instance.collection('reports');
      final last = await reports.orderBy('id', descending: true).limit(1).get();
      final nextId =
          (last.docs.isNotEmpty && last.docs.first.data().containsKey('id'))
          ? (last.docs.first.data()['id'] as int) + 1
          : 1;
      // Ensure any in-progress uploads finish before we collect URLs
      for (final sel in _images) {
        if (sel.url == null && sel.bytes != null) {
          await _uploadImage(sel);
        }
      }

      final imageUrls = _images
          .where((e) => e.url != null)
          .map((e) => e.url!)
          .toList();
      final current = FirebaseAuth.instance.currentUser;

      await reports.add({
        'id': nextId,
        'userId': current?.uid,
        'reportedBy': current?.uid,
        'reporterName': _nameCtrl.text.trim(),
        'reporterEmail': _emailCtrl.text.trim(),
        'reporterPhone': _phoneCtrl.text.trim(),
        'details': _detailsCtrl.text.trim(),
        'state': _selectedState ?? '',
        'district': _selectedDistrict ?? '',
        'type': 'distress',
        'latitude': userLocation!.latitude,
        'longitude': userLocation!.longitude,
        'address': address ?? 'Address unavailable',
        'addressComponents': addressComponents ?? {},
        'status': 'pending',
        'images': imageUrls,
        'imageUrls': imageUrls,
        'createdAt': FieldValue.serverTimestamp(),
      });
      // Optional: activity log
      try {
        // optional: activity log or other side-effects
        // keep non-blocking
      } catch (_) {}
      if (mounted) Navigator.pop(context);
      if (mounted) AppSnackbar.showSuccess(context, 'Report submitted');
    } catch (e) {
      if (mounted) AppSnackbar.showError(context, 'Failed to submit report: $e');
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _loadUserProfileIfAvailable();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _detailsCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadUserProfileIfAvailable() async {
    final current = FirebaseAuth.instance.currentUser;
    if (current == null) return; // guest - no auto-fill
    setState(() => userLoading = true);
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(current.uid)
          .get();
      final data = doc.data();
      final fetchedName = data != null
          ? (data['fullName'] ?? data['name'])
          : null;
      final fetchedEmail = data != null ? (data['email']) : null;
      final fetchedPhone = data != null ? (data['phone']) : null;

      // Apply auto-fill logic
      final finalName = fetchedName ?? current.displayName ?? '';
      final finalEmail = fetchedEmail ?? current.email ?? '';
      final finalPhone = fetchedPhone ?? '';

      if (mounted) {
        _nameCtrl.text = finalName;
        _emailCtrl.text = finalEmail;
        _phoneCtrl.text = finalPhone;
        _detailsCtrl.text = details;
        name = _nameCtrl.text;
        email = _emailCtrl.text;
        phone = _phoneCtrl.text;
        emailVerified = current.emailVerified;
      }
    } catch (e) {
      debugPrint('Failed to load user profile: $e');
    } finally {
      if (mounted) setState(() => userLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return SafeArea(
      child: Container(
        height: mq.size.height * 0.9,
        margin: const EdgeInsets.only(top: 24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 12),
          ],
        ),
        child: Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 16,
            bottom: mq.viewInsets.bottom + 16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(
                    Icons.report_problem,
                    color: Color(0xFF1E3A8A),
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Send Distress Report',
                      style: GoogleFonts.poppins(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: SingleChildScrollView(
                  child: userLoading
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 40.0),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: const [
                              CircularProgressIndicator(),
                              SizedBox(height: 12),
                              Text('Loading user information...'),
                            ],
                          ),
                        )
                      : Form(
                          key: formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildTextField(
                                label: 'Name',
                                icon: Icons.person,
                                controller: _nameCtrl,
                                onChanged: (v) => setState(() => name = v),
                              ),
                              const SizedBox(height: 12),
                              _buildTextField(
                                label: 'Email',
                                icon: Icons.email,
                                controller: _emailCtrl,
                                keyboard: TextInputType.emailAddress,
                                onChanged: (v) => setState(() => email = v),
                                validator: (v) => (v == null || v.isEmpty)
                                    ? 'Required'
                                    : null,
                              ),
                              const SizedBox(height: 6),
                              if (FirebaseAuth.instance.currentUser != null)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: 4.0,
                                    bottom: 8.0,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: emailVerified
                                          ? Colors.green.shade50
                                          : Colors.orange.shade50,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: emailVerified
                                            ? Colors.green
                                            : Colors.orange,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          emailVerified
                                              ? Icons.check_circle
                                              : Icons.warning,
                                          size: 14,
                                          color: emailVerified
                                              ? Colors.green
                                              : Colors.orange,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          emailVerified
                                              ? '✓ Verified Account'
                                              : '⚠ Email Not Verified',
                                          style: TextStyle(
                                            color: emailVerified
                                                ? Colors.green
                                                : Colors.orange,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 12),
                              _buildTextField(
                                label: 'Phone',
                                icon: Icons.phone,
                                controller: _phoneCtrl,
                                keyboard: TextInputType.phone,
                                onChanged: (v) => setState(() => phone = v),
                              ),
                              const SizedBox(height: 12),
                              _buildTextField(
                                label: 'Details',
                                icon: Icons.description,
                                controller: _detailsCtrl,
                                maxLines: 4,
                                onChanged: (v) => setState(() => details = v),
                                validator: (v) => (v == null || v.isEmpty)
                                    ? 'Please describe'
                                    : null,
                              ),
                              const SizedBox(height: 12),
                              ImagePickerSection(
                                images: _images,
                                onAdd: _showImagePickerOptions,
                                onRemove: _removeImageAt,
                              ),
                              const SizedBox(height: 12),
                              // State & District selectors (required)
                              DropdownButtonFormField<String>(
                                decoration: const InputDecoration(
                                  labelText: 'State *',
                                ),
                                value: _selectedState,
                                items: malaysiaRegions.keys
                                    .map(
                                      (s) => DropdownMenuItem(
                                        value: s,
                                        child: Text(s),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) {
                                  setState(() {
                                    _selectedState = v;
                                    _selectedDistrict = null;
                                  });
                                },
                                validator: (v) => (v == null || v.isEmpty)
                                    ? 'Please select a state.'
                                    : null,
                              ),
                              const SizedBox(height: 12),
                              DropdownButtonFormField<String>(
                                decoration: const InputDecoration(
                                  labelText: 'District *',
                                ),
                                value: _selectedDistrict,
                                items:
                                    (_selectedState != null
                                            ? malaysiaRegions[_selectedState] ??
                                                  <String>[]
                                            : <String>[])
                                        .map(
                                          (d) => DropdownMenuItem<String>(
                                            value: d,
                                            child: Text(d),
                                          ),
                                        )
                                        .toList(),
                                onChanged: (_selectedState == null)
                                    ? null
                                    : (v) =>
                                          setState(() => _selectedDistrict = v),
                                validator: (v) => (v == null || v.isEmpty)
                                    ? 'Please select a district.'
                                    : null,
                              ),
                              const SizedBox(height: 12),
                              LocationSection(
                                mapController: _mapController,
                                userLocation: userLocation,
                                address: address,
                                addressLoading: addressLoading,
                                onLocate: _determineAndLocate,
                                onTapMap: _onMapTap,
                              ),
                            ],
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              ActionButtonsSection(
                onCancel: () => Navigator.pop(context),
                onSend: _submit,
                submitting: submitting,
                enabled:
                    (_nameCtrl.text.trim().isNotEmpty &&
                    _emailCtrl.text.trim().isNotEmpty &&
                    _detailsCtrl.text.trim().isNotEmpty &&
                    userLocation != null &&
                    (_selectedState != null && _selectedState!.isNotEmpty) &&
                    (_selectedDistrict != null &&
                        _selectedDistrict!.isNotEmpty)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required String label,
    required IconData icon,
    TextEditingController? controller,
    TextInputType? keyboard,
    int maxLines = 1,
    required Function(String) onChanged,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: Colors.grey.shade50,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
      ),
      keyboardType: keyboard,
      maxLines: maxLines,
      validator: validator,
      onChanged: onChanged,
    );
  }
}

class _SelectedImage {
  Uint8List? bytes;
  String? url;
  String? path;
  _SelectedImage({this.bytes, this.url, this.path});
}

class ImagePickerSection extends StatelessWidget {
  final List<_SelectedImage> images;
  final VoidCallback onAdd;
  final void Function(int) onRemove;

  const ImagePickerSection({
    required this.images,
    required this.onAdd,
    required this.onRemove,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          onTap: onAdd,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 8),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.upload_file,
                    color: Color(0xFF1E3A8A),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Attach Photos (Optional)',
                        style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${images.length} selected',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: Colors.grey),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (images.isNotEmpty)
          SizedBox(
            height: 96,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: images.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (c, i) => Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: images[i].bytes != null
                        ? Image.memory(
                            images[i].bytes!,
                            width: 96,
                            height: 96,
                            fit: BoxFit.cover,
                          )
                        : SizedBox(
                            width: 96,
                            height: 96,
                            child: Container(color: Colors.grey.shade200),
                          ),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: GestureDetector(
                      onTap: () => onRemove(i),
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.5),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        padding: const EdgeInsets.all(4),
                        child: const Icon(
                          Icons.close,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class LocationSection extends StatelessWidget {
  final MapController mapController;
  final LatLng? userLocation;
  final String? address;
  final bool addressLoading;
  final VoidCallback onLocate;
  final void Function(LatLng) onTapMap;

  const LocationSection({
    required this.mapController,
    required this.userLocation,
    required this.address,
    required this.addressLoading,
    required this.onLocate,
    required this.onTapMap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: Colors.white,
            border: Border.all(color: Colors.grey.shade100),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 8),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Location',
                      style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: onLocate,
                    icon: const Icon(Icons.my_location),
                    label: const Text('Locate Me'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1E3A8A),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Tap the map to place a pin at the incident location.',
                style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  height: 180,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.grey.shade200),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.02),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                  child: FlutterMap(
                    mapController: mapController,
                    options: MapOptions(
                      initialCenter: userLocation ?? LatLng(3.1390, 101.6869),
                      initialZoom: _kMapZoom,
                      onTap: (tap, p) => onTapMap(p),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName:
                            'com.WDRC.drc; contact: ariffudin5619@gmail.com',
                      ),
                      MarkerLayer(
                        markers: userLocation != null
                            ? [
                                Marker(
                                  point: userLocation!,
                                  width: 40,
                                  height: 40,
                                  child: const Icon(
                                    Icons.location_on,
                                    color: Colors.red,
                                    size: 40,
                                  ),
                                ),
                              ]
                            : [],
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 12),
              // Address display
              if (addressLoading)
                Row(
                  children: [
                    const SizedBox(width: 6),
                    const CircularProgressIndicator(),
                    const SizedBox(width: 10),
                    Text('Resolving address...', style: GoogleFonts.poppins()),
                  ],
                )
              else
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: Colors.grey.shade50,
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.location_on, color: Colors.blue.shade700),
                      const SizedBox(width: 10),
                      Expanded(
                        child: address != null && address!.isNotEmpty
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    address!,
                                    style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    userLocation != null
                                        ? '${userLocation!.latitude.toStringAsFixed(6)}, ${userLocation!.longitude.toStringAsFixed(6)}'
                                        : '',
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              )
                            : Text(
                                'Address unavailable',
                                style: GoogleFonts.poppins(
                                  color: Colors.grey[700],
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class ActionButtonsSection extends StatelessWidget {
  final VoidCallback onCancel;
  final VoidCallback onSend;
  final bool submitting;
  final bool enabled;

  const ActionButtonsSection({
    required this.onCancel,
    required this.onSend,
    required this.submitting,
    required this.enabled,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: onCancel,
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: Colors.grey.shade300),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: Text('Cancel', style: GoogleFonts.poppins()),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ElevatedButton(
            onPressed: enabled && !submitting ? onSend : null,
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              backgroundColor: const Color(0xFF1E3A8A),
            ),
            child: submitting
                ? const SizedBox(
                    height: 16,
                    width: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    'Send',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                  ),
          ),
        ),
      ],
    );
  }
}
