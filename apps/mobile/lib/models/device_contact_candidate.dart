/// A person from the device phone book, ready for Ember import.
class DeviceContactCandidate {
  const DeviceContactCandidate({
    required this.id,
    required this.name,
    this.phone,
    this.email,
  });

  final String id;
  final String name;
  final String? phone;
  final String? email;

  bool get hasReachableDetail =>
      (phone != null && phone!.isNotEmpty) ||
      (email != null && email!.isNotEmpty);
}
