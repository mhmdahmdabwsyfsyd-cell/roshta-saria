import 'package:cloud_firestore/cloud_firestore.dart';

class UserProfile {
  const UserProfile({
    required this.uid,
    required this.fullName,
    required this.role,
    this.pharmacyName,
    this.location,
    this.locationLabel,
    this.phone,
    this.contactType,
  });

  final String uid;
  final String fullName;
  final String role;
  final String? pharmacyName;
  final GeoPoint? location;
  final String? locationLabel;
  final String? phone;
  final String? contactType;

  bool get isPharmacy => role == 'pharmacy';
  bool get isPatient => role == 'patient';

  UserProfile copyWith({
    String? fullName,
    String? role,
    String? pharmacyName,
    GeoPoint? location,
    String? locationLabel,
    String? phone,
    String? contactType,
  }) {
    return UserProfile(
      uid: uid,
      fullName: fullName ?? this.fullName,
      role: role ?? this.role,
      pharmacyName: pharmacyName ?? this.pharmacyName,
      location: location ?? this.location,
      locationLabel: locationLabel ?? this.locationLabel,
      phone: phone ?? this.phone,
      contactType: contactType ?? this.contactType,
    );
  }

  factory UserProfile.fromMap(String uid, Map<String, dynamic> data) {
    return UserProfile(
      uid: uid,
      fullName: data['fullName']?.toString() ?? '',
      role: data['role']?.toString() ?? '',
      pharmacyName: data['pharmacyName']?.toString(),
      location: data['location'] is GeoPoint
          ? data['location'] as GeoPoint
          : null,
      locationLabel: data['locationLabel']?.toString(),
      phone: data['phone']?.toString(),
      contactType: data['contactType']?.toString(),
    );
  }
}
