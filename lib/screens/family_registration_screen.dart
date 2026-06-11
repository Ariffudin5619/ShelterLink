import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drc/utils/app_snackbar.dart';
import '../services/family_service.dart';

class FamilyRegistrationScreen extends StatefulWidget {
  final String shelterId;
  final String shelterName;
  final int capacity;
  final int occupancy;
  const FamilyRegistrationScreen({
    super.key,
    required this.shelterId,
    required this.shelterName,
    required this.capacity,
    required this.occupancy,
  });

  @override
  State<FamilyRegistrationScreen> createState() =>
      _FamilyRegistrationScreenState();
}

class _FamilyRegistrationScreenState extends State<FamilyRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _familyNameCtrl = TextEditingController();
  final _contactNameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  int _memberCount = 1;
  int _step = 1;
  bool _submitting = false;

  // dynamic member controllers
  List<TextEditingController> _memberNameCtrls = [];
  List<TextEditingController> _memberIcCtrls = [];
  List<TextEditingController> _memberAgeCtrls = [];
  List<String> _memberGender = [];

  final FamilyService _svc = FamilyService();

  @override
  void initState() {
    super.initState();
    _ensureMemberControllers(1);
  }

  void _ensureMemberControllers(int count) {
    while (_memberNameCtrls.length < count) {
      _memberNameCtrls.add(TextEditingController());
      _memberIcCtrls.add(TextEditingController());
      _memberAgeCtrls.add(TextEditingController());
      _memberGender.add('Male');
    }
    while (_memberNameCtrls.length > count) {
      _memberNameCtrls.removeLast().dispose();
      _memberIcCtrls.removeLast().dispose();
      _memberAgeCtrls.removeLast().dispose();
      _memberGender.removeLast();
    }
  }

  @override
  void dispose() {
    _familyNameCtrl.dispose();
    _contactNameCtrl.dispose();
    _phoneCtrl.dispose();
    for (final c in _memberNameCtrls) c.dispose();
    for (final c in _memberIcCtrls) c.dispose();
    for (final c in _memberAgeCtrls) c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final available = widget.capacity - widget.occupancy;
    return Scaffold(
      appBar: AppBar(title: Text('Register Family — ${widget.shelterName}')),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: _submitting
            ? const Center(child: CircularProgressIndicator())
            : (_step == 1 ? _buildFamilyForm(available) : _buildMembersForm()),
      ),
    );
  }

  Widget _buildFamilyForm(int available) {
    return Form(
      key: _formKey,
      child: ListView(
        children: [
          TextFormField(
            controller: _familyNameCtrl,
            decoration: const InputDecoration(labelText: 'Family Name'),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Required' : null,
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _contactNameCtrl,
            decoration: const InputDecoration(labelText: 'Contact Person'),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Required' : null,
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _phoneCtrl,
            decoration: const InputDecoration(labelText: 'Phone Number'),
            keyboardType: TextInputType.phone,
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Required' : null,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Text('Number of Family Members:'),
              const SizedBox(width: 12),
              DropdownButton<int>(
                value: _memberCount,
                items:
                    List.generate(
                          available > 20
                              ? 20
                              : (available <= 0 ? 1 : available),
                          (i) => i + 1,
                        )
                        .map(
                          (i) => DropdownMenuItem(value: i, child: Text('$i')),
                        )
                        .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() {
                    _memberCount = v;
                    _ensureMemberControllers(_memberCount);
                  });
                },
              ),
            ],
          ),
          if (available <= 0)
            Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: Text(
                'No space available (capacity full)',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () {
              if (!_formKey.currentState!.validate()) return;
                if (_memberCount > available) {
                AppSnackbar.showError(context, 'Not enough space available in this shelter.');
                return;
              }
              setState(() => _step = 2);
            },
            child: const Text('Next: Enter Members'),
          ),
        ],
      ),
    );
  }

  Widget _buildMembersForm() {
    final List<Widget> items = [];
    for (int i = 0; i < _memberCount; i++) {
      items.add(
        Card(
          margin: const EdgeInsets.symmetric(vertical: 8),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Member ${i + 1}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _memberNameCtrls[i],
                  decoration: const InputDecoration(labelText: 'Full Name'),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _memberIcCtrls[i],
                  decoration: const InputDecoration(
                    labelText: 'IC/Passport Number',
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _memberAgeCtrls[i],
                  decoration: const InputDecoration(labelText: 'Age'),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: _memberGender[i],
                  items: const [
                    DropdownMenuItem(value: 'Male', child: Text('Male')),
                    DropdownMenuItem(value: 'Female', child: Text('Female')),
                    DropdownMenuItem(value: 'Other', child: Text('Other')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _memberGender[i] = v);
                  },
                  decoration: const InputDecoration(labelText: 'Gender'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    items.add(const SizedBox(height: 12));
    items.add(
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          TextButton(
            onPressed: () => setState(() => _step = 1),
            child: const Text('Back'),
          ),
          ElevatedButton(
            onPressed: _submit,
            child: const Text('Submit Registration'),
          ),
        ],
      ),
    );

    return ListView(children: items);
  }

  Future<void> _submit() async {
    // validate members
    for (int i = 0; i < _memberCount; i++) {
      if (_memberNameCtrls[i].text.trim().isEmpty ||
          _memberIcCtrls[i].text.trim().isEmpty ||
          _memberAgeCtrls[i].text.trim().isEmpty) {
        AppSnackbar.showWarning(context, 'Please complete all member details');
        return;
      }
    }
    setState(() => _submitting = true);
    final members = List.generate(
      _memberCount,
      (i) => {
        'fullName': _memberNameCtrls[i].text.trim(),
        'icNumber': _memberIcCtrls[i].text.trim(),
        'age': int.tryParse(_memberAgeCtrls[i].text.trim()) ?? 0,
        'gender': _memberGender[i],
      },
    );

    try {
      await _svc.registerFamily(
        shelterId: widget.shelterId,
        familyName: _familyNameCtrl.text.trim(),
        contactName: _contactNameCtrl.text.trim(),
        phoneNumber: _phoneCtrl.text.trim(),
        memberCount: _memberCount,
        members: members,
      );
      if (mounted) {
        AppSnackbar.showSuccess(context, 'Family registered successfully');
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted)
        AppSnackbar.showError(context, 'Registration failed: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }
}
