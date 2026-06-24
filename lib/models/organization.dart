class Organization {
  final String id;
  final String name;
  final String status;
  final String? contactEmail;
  final int maxEmployees;
  final DateTime createdAt;

  Organization({
    required this.id,
    required this.name,
    required this.status,
    this.contactEmail,
    this.maxEmployees = 10,
    required this.createdAt,
  });

  bool get isActive => status == 'active' || status == 'trial';

  factory Organization.fromMap(Map<String, dynamic> map) {
    return Organization(
      id: map['id']?.toString() ?? '',
      name: map['name'] ?? '',
      status: map['status'] ?? 'active',
      contactEmail: map['contact_email'],
      maxEmployees: map['max_employees'] ?? 10,
      createdAt: map['created_at'] != null 
        ? DateTime.parse(map['created_at'].toString()) 
        : DateTime.now(),
    );
  }
}
