import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class SearchFilters extends StatelessWidget {
  final TextEditingController controller;
  final String roleFilter;
  final void Function(String) onRoleSelected;
  final void Function(String) onSearch;
  const SearchFilters({super.key, required this.controller, required this.roleFilter, required this.onRoleSelected, required this.onSearch});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      // Use Wrap for chips to avoid overflow on small screens
      return Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
        SizedBox(width: constraints.maxWidth < 420 ? constraints.maxWidth : 420, child: TextField(controller: controller, onChanged: onSearch, decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: 'Search users', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), isDense: true))),
        ChoiceChip(label: Text('All', style: GoogleFonts.poppins()), selected: roleFilter=='all', onSelected: (_) => onRoleSelected('all')),
        ChoiceChip(label: Text('Admins', style: GoogleFonts.poppins()), selected: roleFilter=='admin', onSelected: (_) => onRoleSelected('admin')),
        ChoiceChip(label: Text('Officers', style: GoogleFonts.poppins()), selected: roleFilter=='officer', onSelected: (_) => onRoleSelected('officer')),
      ]);
    });
  }
}
