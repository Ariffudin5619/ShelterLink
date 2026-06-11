import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:drc/utils/app_snackbar.dart';
import '../services/role_service.dart';
import '../services/activity_logger.dart';

class ShelterFormScreen extends StatefulWidget {
  const ShelterFormScreen({super.key});

  @override
  State<ShelterFormScreen> createState() => _ShelterFormScreenState();
}

class _ShelterFormScreenState extends State<ShelterFormScreen> {
  final _db = FirebaseFirestore.instance;
  final _storage = FirebaseStorage.instance;

  // Controllers
  late final TextEditingController _nameCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _capacityCtrl;
  late final TextEditingController _volunteersCtrl;
  late final TextEditingController _notesCtrl;

  bool _loading = false;
  bool _saving = false;
  bool _isEditMode = false;
  String? _shelterId;

  // status and facilities
  final List<String> _allFacilities = ['Food', 'Water', 'Medical Supplies', 'Baby Supplies', 'Clothing', 'Blankets', 'Hygiene Items', 'Other'];
  final Set<String> _selectedFacilities = {};
  String _status = 'online';

  // image handling
  String? _existingImageUrl;
  Uint8List? _pickedImageBytes;
  String? _originalImageUrl;

  Map<String, dynamic>? _originalData;

  @override
  void initState() {
    _nameCtrl = TextEditingController();
    _addressCtrl = TextEditingController();
    _capacityCtrl = TextEditingController();
    _volunteersCtrl = TextEditingController();
    _notesCtrl = TextEditingController();
    super.initState();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _capacityCtrl.dispose();
    _volunteersCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final args = ModalRoute.of(context)?.settings.arguments;
    String? id;
    if (args is String) id = args;
    else if (args is Map) id = (args['shelterId'] ?? args['id'])?.toString();
    if (id != null && !_isEditMode) {
      _isEditMode = true;
      _shelterId = id;
      _loadShelter(id);
    }
  }

  Future<void> _loadShelter(String id) async {
    setState(() => _loading = true);
    try {
      final doc = await _db.collection('shelters').doc(id).get();
      if (!doc.exists) {
        if (context.mounted) AppSnackbar.showError(context, 'Shelter not found');
        setState(() => _loading = false);
        return;
      }
      final data = doc.data() ?? {};
      _originalData = Map<String, dynamic>.from(data);

      _nameCtrl.text = (data['shelterName'] ?? data['name'] ?? data['Name'] ?? '').toString();
      _addressCtrl.text = (data['address'] ?? data['Address'] ?? '').toString();
      _capacityCtrl.text = (data['capacity'] ?? data['Capacity'])?.toString() ?? '';
      _volunteersCtrl.text = (data['volunteers'] ?? data['volunteers_count'] ?? data['Volunteers'])?.toString() ?? '0';
      _notesCtrl.text = (data['notes'] ?? data['description'] ?? '')?.toString() ?? '';

      // status
      _status = (data['shelterStatus'] ?? (data['isActive'] == false ? 'offline' : 'online') ?? 'online').toString();

      // facilities
      final fac = data['facilities'] ?? data['Facilities'] ?? data['facility'] ?? [];
      if (fac is List) {
        _selectedFacilities.clear();
        for (final f in fac) {
          _selectedFacilities.add(f.toString());
        }
      }

      // image
      _existingImageUrl = (data['imageUrl'] ?? data['image_url'] ?? data['image'])?.toString();
      _originalImageUrl = _existingImageUrl;
      // Migrate legacy 'name' -> 'shelterName' if necessary
      if ((data['shelterName'] == null || (data['shelterName'] as String).isEmpty) && (data['name'] != null)) {
        try {
          await _db.collection('shelters').doc(id).update({'shelterName': data['name'], 'name': FieldValue.delete()});
          // update original data so subsequent comparisons are correct
          _originalData?['shelterName'] = data['name'];
          _originalData?.remove('name');
        } catch (_) {}
      }
    } catch (e) {
      if (context.mounted) AppSnackbar.showError(context, 'Failed to load shelter: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final XFile? xf = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 80);
    if (xf == null) return;
    final bytes = await xf.readAsBytes();
    setState(() => _pickedImageBytes = bytes);
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final col = _db.collection('shelters');
      final user = FirebaseAuth.instance.currentUser;
      // Authorization: only shelter_manager role or assigned manager may update
      if (_isEditMode && _shelterId != null) {
        final role = await RoleService.fetchRole(user);
        final managerId = _originalData?['managerId']?.toString();
        final authorized = role.toLowerCase() == 'shelter_manager' || (managerId != null && user != null && user.uid == managerId);
        if (!authorized) {
          if (context.mounted) AppSnackbar.showError(context, 'Permission denied.');
          setState(() => _saving = false);
          return;
        }
        final docRef = col.doc(_shelterId);
        final updateMap = <String, dynamic>{};

        // compare and add changed fields
        void addIfChanged(String key, dynamic newVal) {
          final orig = _originalData?[key];
          if (orig == null && (newVal == null || (newVal is String && newVal.isEmpty))) return;
          if (orig is num && newVal is String) {
            if (orig.toString() != newVal) updateMap[key] = newVal;
          } else if (orig is List && newVal is List) {
            if (orig.toString() != newVal.toString()) updateMap[key] = newVal;
          } else {
            if (orig?.toString() != newVal?.toString()) updateMap[key] = newVal;
          }
        }

        addIfChanged('shelterName', _nameCtrl.text.trim());
        addIfChanged('address', _addressCtrl.text.trim());
        addIfChanged('capacity', int.tryParse(_capacityCtrl.text.trim()) ?? null);
        addIfChanged('volunteers', int.tryParse(_volunteersCtrl.text.trim()) ?? null);
        addIfChanged('notes', _notesCtrl.text.trim());
        addIfChanged('shelterStatus', _status);
        addIfChanged('facilities', _selectedFacilities.toList());

        // image handling
        // Validate capacity cannot be set lower than current occupancy
        final origOcc = _originalData?['occupancy'] ?? _originalData?['occupied'] ?? _originalData?['Occupancy'];
        int currentOcc = 0;
        if (origOcc != null) {
          if (origOcc is int) currentOcc = origOcc;
          else currentOcc = int.tryParse(origOcc.toString()) ?? 0;
        }
        if (updateMap.containsKey('capacity')) {
          final raw = updateMap['capacity'];
          final newCap = raw is int ? raw : int.tryParse(raw?.toString() ?? '');
          if (newCap != null && newCap < currentOcc) {
            if (context.mounted) AppSnackbar.showWarning(context, 'Capacity cannot be lower than the current occupancy.');
            setState(() => _saving = false);
            return;
          }
        }

        if (_pickedImageBytes != null) {
          final path = 'shelter_images/${_shelterId}/${DateTime.now().millisecondsSinceEpoch}.jpg';
          final ref = _storage.ref().child(path);
          await ref.putData(_pickedImageBytes!, SettableMetadata(contentType: 'image/jpeg'));
          final url = await ref.getDownloadURL();
          updateMap['imageUrl'] = url;
        }

        if (updateMap.isNotEmpty) {
          updateMap['updatedAt'] = FieldValue.serverTimestamp();
          await docRef.update(updateMap);
        }

        if (context.mounted) AppSnackbar.showSuccess(context, 'Shelter updated successfully.');
        // return to detail and force reload by replacing detail route
        if (context.mounted) {
          Navigator.pop(context);
          Navigator.pushReplacementNamed(context, '/shelter_detail', arguments: _shelterId);
        }
      } else {
        // CREATE mode — require shelter manager to create
        final role = await RoleService.fetchRole(user);
        if (role.toLowerCase() != 'shelter_manager') {
          if (context.mounted) AppSnackbar.showError(context, 'Permission denied.');
          setState(() => _saving = false);
          return;
        }
        // CREATE mode
        final data = {
          'shelterName': _nameCtrl.text.trim(),
          'address': _addressCtrl.text.trim(),
          'capacity': int.tryParse(_capacityCtrl.text.trim()) ?? 0,
          'volunteers': int.tryParse(_volunteersCtrl.text.trim()) ?? 0,
          'notes': _notesCtrl.text.trim(),
          'shelterStatus': _status,
          'facilities': _selectedFacilities.toList(),
          'createdAt': FieldValue.serverTimestamp(),
        };
        final docRef = await col.add(data);
        if (_pickedImageBytes != null) {
          final path = 'shelter_images/${docRef.id}/${DateTime.now().millisecondsSinceEpoch}.jpg';
          final ref = _storage.ref().child(path);
          await ref.putData(_pickedImageBytes!, SettableMetadata(contentType: 'image/jpeg'));
          final url = await ref.getDownloadURL();
          await docRef.update({'imageUrl': url});
        }
        if (context.mounted) AppSnackbar.showSuccess(context, 'Shelter created successfully.');
        if (context.mounted) Navigator.pop(context, true);
      }
    } catch (e) {
      if (context.mounted) AppSnackbar.showError(context, 'Save failed: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_isEditMode ? 'Edit Shelter' : 'Create Shelter')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : FutureBuilder<bool>(
                future: _isEditMode && _shelterId != null
                    ? FirebaseFirestore.instance.collection('shelters').doc(_shelterId).get().then((doc) => RoleService.canManageShelter(FirebaseAuth.instance.currentUser, doc))
                    : RoleService.isShelterManager(FirebaseAuth.instance.currentUser),
                builder: (context, roleSnap) {
                  final canEdit = roleSnap.data == true;
                  return ListView(
                    children: [
                      // image preview
                      Container(
                        height: 160,
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), color: Theme.of(context).colorScheme.primaryContainer),
                        child: _pickedImageBytes != null
                            ? Image.memory(_pickedImageBytes!, fit: BoxFit.cover, width: double.infinity)
                            : (_existingImageUrl != null && _existingImageUrl!.isNotEmpty)
                                ? Image.network(_existingImageUrl!, fit: BoxFit.cover, width: double.infinity)
                                : Center(child: Icon(Icons.image, size: 48, color: Colors.grey[700])),
                      ),
                      const SizedBox(height: 12),
                      const ListTile(
                        title: Text('Basic Info'),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: Column(children: [
                          TextField(controller: _nameCtrl, readOnly: !canEdit, decoration: InputDecoration(labelText: 'Shelter Name', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)))),
                          const SizedBox(height: 12),
                          Row(children: [
                            const Text('Volunteers:', style: TextStyle(fontWeight: FontWeight.w600)),
                            const SizedBox(width: 12),
                            IconButton(onPressed: canEdit ? () => setState(() {
                              final current = int.tryParse(_volunteersCtrl.text) ?? 0;
                              _volunteersCtrl.text = (current > 0 ? current - 1 : 0).toString();
                            }) : null, icon: const Icon(Icons.remove_circle_outline)),
                            Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.black12)), child: Text(_volunteersCtrl.text)),
                            IconButton(onPressed: canEdit ? () => setState(() {
                              final current = int.tryParse(_volunteersCtrl.text) ?? 0;
                              _volunteersCtrl.text = (current + 1).toString();
                            }) : null, icon: const Icon(Icons.add_circle_outline)),
                          ]),
                          const SizedBox(height: 12),
                          TextField(controller: _addressCtrl, readOnly: !canEdit, decoration: InputDecoration(labelText: 'Address', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)))),
                          const SizedBox(height: 12),
                          TextField(controller: _capacityCtrl, readOnly: !canEdit, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'Capacity', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)))),
                          const SizedBox(height: 12),
                          Wrap(spacing: 8, children: _allFacilities.map((f) => FilterChip(label: Text(f), selected: _selectedFacilities.contains(f), onSelected: canEdit ? (v) => setState(() => v ? _selectedFacilities.add(f) : _selectedFacilities.remove(f)) : null)).toList()),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(value: _status, items: const [
                            DropdownMenuItem(value: 'online', child: Text('Online')),
                            DropdownMenuItem(value: 'offline', child: Text('Offline')),
                          ], onChanged: canEdit ? (v) => setState(() => _status = v ?? 'online') : null, decoration: const InputDecoration(labelText: 'Status', border: OutlineInputBorder())),
                          const SizedBox(height: 12),
                          TextField(controller: _notesCtrl, readOnly: !canEdit, maxLines: 3, decoration: InputDecoration(labelText: 'Notes', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)))),
                          const SizedBox(height: 12),
                          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                            const SizedBox(width: 12),
                            ElevatedButton(onPressed: !_saving && canEdit ? _save : () {
                              if (!canEdit && context.mounted) AppSnackbar.showError(context, 'Permission denied: only shelter managers may edit');
                            }, child: Text(_isEditMode ? 'Save Changes' : 'Create Shelter')),
                          ])
                        ]),
                      ),
                    ],
                  );
                },
              ),
            ),
      floatingActionButton: FloatingActionButton(onPressed: _pickImage, child: const Icon(Icons.photo)),
    );
  }
}
