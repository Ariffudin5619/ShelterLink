import 'package:flutter/material.dart';

class StateManagementScreen extends StatefulWidget {
  const StateManagementScreen({super.key});

  @override
  State<StateManagementScreen> createState() => _StateManagementScreenState();
}

class _StateManagementScreenState extends State<StateManagementScreen> {
  final Map<String, List<String>> _states = {
    'Negeri A': ['District 1', 'District 2'],
    'Negeri B': ['District 3'],
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('State Management')),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: ElevatedButton.icon(
              onPressed: () =>
                  setState(() => _states['Negeri C'] = ['New District']),
              icon: const Icon(Icons.add),
              label: const Text('Add State'),
            ),
          ),
          ..._states.entries
              .map(
                (e) => ExpansionTile(
                  title: Text(e.key),
                  children: e.value
                      .map((d) => ListTile(title: Text(d)))
                      .toList(),
                ),
              )
              .toList(),
        ],
      ),
    );
  }
}
