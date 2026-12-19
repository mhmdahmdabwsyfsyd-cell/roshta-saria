import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/localization/app_locale.dart';

class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    this.requestId,
    this.pharmacyName,
    this.availability,
    this.isRead = false,
    this.createdAt,
  });

  final String id;
  final String title;
  final String body;
  final String type;
  final String? requestId;
  final String? pharmacyName;
  final String? availability;
  final bool isRead;
  final Timestamp? createdAt;

  factory AppNotification.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    return AppNotification(
      id: doc.id,
      title:
          data['title']?.toString() ??
          AppLocale.text('إشعار جديد', 'New notification'),
      body: data['body']?.toString() ?? '',
      type: data['type']?.toString() ?? 'general',
      requestId: data['requestId']?.toString(),
      pharmacyName: data['pharmacyName']?.toString(),
      availability: data['availability']?.toString(),
      isRead: data['isRead'] == true,
      createdAt: data['createdAt'] is Timestamp
          ? data['createdAt'] as Timestamp
          : null,
    );
  }
}
