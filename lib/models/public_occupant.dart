class PublicOccupant {
  final String fullName;
  final int age;

  PublicOccupant({required this.fullName, required this.age});

  factory PublicOccupant.fromMap(Map<String, dynamic> m) {
    final name = (m['fullName'] ?? m['name'] ?? '').toString();
    final ageVal = m['age'];
    final age = (ageVal is int)
        ? ageVal
        : int.tryParse(ageVal?.toString() ?? '') ?? 0;
    return PublicOccupant(fullName: name, age: age);
  }
}
