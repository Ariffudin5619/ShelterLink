import 'package:flutter/material.dart';
import 'package:drc/utils/app_snackbar.dart';

class DistressReportScreen extends StatefulWidget {
  const DistressReportScreen({super.key});

  @override
  State<DistressReportScreen> createState() => _DistressReportScreenState();
}

class _DistressReportScreenState extends State<DistressReportScreen> {
  int _step = 0;
  bool _submitting = false;
  String? _selectedState;
  String? _selectedDistrict;

  final Map<String, List<String>> _stateDistricts = {
    'Kedah': ['Kubang Pasu', 'Kuala Muda', 'Baling'],
    'Selangor': ['Petaling', 'Gombak', 'Klang'],
    'Perak': ['Kinta', 'Larut', 'Hilir Perak'],
  };

  void _submit() async {
    setState(() => _submitting = true);
    await Future.delayed(const Duration(seconds: 2));
    setState(() => _submitting = false);
    AppSnackbar.showSuccess(context, 'Submitted\nState: ${_selectedState ?? '-'}\nDistrict: ${_selectedDistrict ?? '-'}');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Distress Report')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Stepper(
              currentStep: _step,
              onStepContinue: () {
                if (_step == 0) {
                  // require state and district selection
                  if ((_selectedState ?? '').isEmpty ||
                      (_selectedDistrict ?? '').isEmpty) {
                    AppSnackbar.showWarning(context, 'Please select State and District');
                    return;
                  }
                }
                if (_step < 2) setState(() => _step++);
              },
              onStepCancel: _step > 0 ? () => setState(() => _step--) : null,
              steps: [
                Step(
                  title: const Text('Location'),
                  content: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<String>(
                        decoration: const InputDecoration(labelText: 'State *'),
                        value: _selectedState,
                        items: _stateDistricts.keys
                            .map(
                              (s) => DropdownMenuItem(value: s, child: Text(s)),
                            )
                            .toList(),
                        onChanged: (v) {
                          setState(() {
                            _selectedState = v;
                            _selectedDistrict = null;
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        decoration: const InputDecoration(
                          labelText: 'District *',
                        ),
                        value: _selectedDistrict,
                        items:
                            (_selectedState != null
                                    ? _stateDistricts[_selectedState] ??
                                          <String>[]
                                    : <String>[])
                                .map(
                                  (d) => DropdownMenuItem<String>(
                                    value: d,
                                    child: Text(d),
                                  ),
                                )
                                .toList(),
                        onChanged: (v) => setState(() => _selectedDistrict = v),
                      ),
                    ],
                  ),
                ),
                Step(
                  title: const Text('Details'),
                  content: const Text(
                    'Describe the situation and resources needed.',
                  ),
                ),
                Step(
                  title: const Text('Contact'),
                  content: const Text('Provide contact details (optional).'),
                ),
              ],
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 12.0,
                vertical: 8,
              ),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _submitting ? null : _submit,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: _submitting
                        ? const SizedBox(
                            key: ValueKey('loading'),
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text('Submit Report', key: ValueKey('label')),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
