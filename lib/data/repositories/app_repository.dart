import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geoflutterfire_plus/geoflutterfire_plus.dart';

import '../../core/localization/app_locale.dart';
import '../../core/utils/image_helper.dart';
import '../../domain/entities/app_notification.dart';
import '../../domain/entities/user_profile.dart';

class AppRepository {
  AppRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  Stream<User?> authStateChanges() => FirebaseAuth.instance.authStateChanges();

  Future<UserProfile?> getProfile(String uid) async {
    final snapshot = await _firestore.collection('users').doc(uid).get();
    if (!snapshot.exists) return null;
    return UserProfile.fromMap(uid, snapshot.data()!);
  }

  Stream<UserProfile?> watchProfile(String uid) {
    return _firestore.collection('users').doc(uid).snapshots().map((snapshot) {
      if (!snapshot.exists) return null;
      return UserProfile.fromMap(uid, snapshot.data()!);
    });
  }

  Future<void> saveProfile(UserProfile profile) async {
    await _firestore
        .collection('users')
        .doc(profile.uid)
        .set({
          'fullName': profile.fullName,
          'role': profile.role,
          'pharmacyName': profile.pharmacyName,
          'location': profile.location,
          'locationLabel': profile.locationLabel,
          'phone': profile.phone,
          'contactType': profile.contactType,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true))
        .timeout(
          const Duration(seconds: 15),
          onTimeout: () => throw TimeoutException(
            AppLocale.text(
              'استغرق حفظ البيانات وقتاً أطول من المتوقع',
              'Saving the profile took longer than expected',
            ),
          ),
        );
  }

  Future<void> updateUserLocation({
    required String uid,
    required GeoPoint location,
    String? locationLabel,
  }) async {
    await _firestore.collection('users').doc(uid).set({
      'location': location,
      'locationLabel': locationLabel,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<Position> getCurrentLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception(
        AppLocale.text(
          'خدمات تحديد الموقع (GPS) غير مفعلة',
          'Location services (GPS) are disabled',
        ),
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw Exception(
        AppLocale.text(
          'يرجى السماح للتطبيق بصلاحية الوصول للموقع',
          'Please allow location permission for the app',
        ),
      );
    }

    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
  }

  Future<String> createRequest({
    required File image,
    required String note,
    required UserProfile patient,
    GeoPoint? customLocation,
    String? customLocationLabel,
  }) async {
    GeoPoint finalLocation;
    String? finalLabel = customLocationLabel ?? patient.locationLabel;

    if (customLocation != null) {
      finalLocation = customLocation;
    } else if (patient.location != null) {
      finalLocation = patient.location!;
    } else {
      final position = await getCurrentLocation();
      finalLocation = GeoPoint(position.latitude, position.longitude);
    }

    final reference = _firestore.collection('requests').doc();
    final imageBase64 = await ImageHelper.compressAndEncode(image);
    final geoPoint = GeoFirePoint(finalLocation);

    await reference.set({
      'patientId': patient.uid,
      'patientName': patient.fullName,
      'patientLocation': finalLocation,
      'patientLocationLabel': finalLabel,
      'patientGeo': geoPoint.data,
      'imageBase64': imageBase64,
      'note': note,
      'status': 'pending',
      'responseCount': 0,
      'createdAt': FieldValue.serverTimestamp(),
    });

    if (patient.location == null) {
      await updateUserLocation(
        uid: patient.uid,
        location: finalLocation,
        locationLabel: finalLabel,
      );
    }

    return reference.id;
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> activeRequests() {
    return _firestore
        .collection('requests')
        .where('status', isEqualTo: 'pending')
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> responses(String requestId) {
    return _firestore
        .collection('requests')
        .doc(requestId)
        .collection('responses')
        .snapshots();
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> requestStream(
    String requestId,
  ) {
    return _firestore.collection('requests').doc(requestId).snapshots();
  }

  Future<void> submitResponse({
    required String requestId,
    required UserProfile pharmacy,
    required String availability,
    String? availableItems,
    String? patientId,
  }) async {
    if (pharmacy.location == null) {
      throw Exception(
        AppLocale.text(
          'يرجى تحديد موقع الصيدلية أولاً من إعدادات الملف الشخصي',
          'Please set the pharmacy location first from profile settings',
        ),
      );
    }

    final requestRef = _firestore.collection('requests').doc(requestId);
    final responseRef = requestRef.collection('responses').doc(pharmacy.uid);

    await responseRef.set({
      'pharmacyId': pharmacy.uid,
      'pharmacyName': pharmacy.pharmacyName ?? pharmacy.fullName,
      'pharmacyLocation': pharmacy.location,
      'pharmacyLocationLabel': pharmacy.locationLabel,
      'availability': availability,
      'availableItems': availableItems,
      'phone': pharmacy.phone,
      'contactType': pharmacy.contactType ?? 'both',
      'respondedAt': FieldValue.serverTimestamp(),
    });

    String? targetPatientId = patientId;
    if (targetPatientId == null || targetPatientId.isEmpty) {
      final reqSnap = await requestRef.get();
      targetPatientId = reqSnap.data()?['patientId']?.toString();
    }

    final batch = _firestore.batch();
    batch.update(requestRef, {
      'lastResponseAt': FieldValue.serverTimestamp(),
      'lastPharmacyName': pharmacy.pharmacyName ?? pharmacy.fullName,
    });

    if (targetPatientId != null && targetPatientId.isNotEmpty) {
      final notifRef = _firestore
          .collection('users')
          .doc(targetPatientId)
          .collection('notifications')
          .doc('${requestId}_${pharmacy.uid}');

      final pharmacyTitle = pharmacy.pharmacyName ?? pharmacy.fullName;
      final statusSummary = availability == 'full'
          ? AppLocale.text(
              'الدواء متاح بالكامل في $pharmacyTitle',
              'Full items available at $pharmacyTitle',
            )
          : AppLocale.text(
              'متاح أجزاء في $pharmacyTitle: ${availableItems ?? ''}',
              'Partial items available at $pharmacyTitle: ${availableItems ?? ''}',
            );

      batch.set(notifRef, {
        'title': AppLocale.text(
          'رد جديد على روشتتك',
          'New reply on your prescription',
        ),
        'body': statusSummary,
        'type': 'pharmacy_reply',
        'requestId': requestId,
        'pharmacyName': pharmacyTitle,
        'availability': availability,
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }

    await batch.commit();
  }

  Future<void> acceptRequest({
    required String requestId,
    required UserProfile pharmacy,
  }) async {
    if (pharmacy.location == null) {
      throw Exception(
        AppLocale.text(
          'يرجى تحديد موقع الصيدلية أولاً',
          'Please set the pharmacy location first',
        ),
      );
    }

    final requestRef = _firestore.collection('requests').doc(requestId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(requestRef);
      if (!snapshot.exists) {
        throw Exception(
          AppLocale.text(
            'انتهت صلاحية هذا الطلب',
            'This request is no longer active',
          ),
        );
      }
      final data = snapshot.data();
      if (data?['status'] != 'pending') {
        throw Exception(
          AppLocale.text(
            'تم قبول هذا الطلب بواسطة صيدلية أخرى',
            'This request was already accepted by another pharmacy',
          ),
        );
      }

      transaction.update(requestRef, {
        'status': 'accepted',
        'acceptedBy': pharmacy.uid,
        'acceptedPharmacyName': pharmacy.pharmacyName ?? pharmacy.fullName,
        'acceptedPharmacyPhone': pharmacy.phone,
        'acceptedPharmacyLocation': pharmacy.location,
        'acceptedAt': FieldValue.serverTimestamp(),
      });

      final patientId = data?['patientId']?.toString();
      if (patientId != null && patientId.isNotEmpty) {
        final notificationRef = _firestore
            .collection('users')
            .doc(patientId)
            .collection('notifications')
            .doc(requestId);
        final pharmacyTitle = pharmacy.pharmacyName ?? pharmacy.fullName;
        transaction.set(notificationRef, {
          'title': AppLocale.text(
            'تم قبول روشتتك',
            'Your prescription was accepted',
          ),
          'body': AppLocale.text(
            'قبلت $pharmacyTitle طلبك وهي بانتظارك',
            '$pharmacyTitle accepted your request and is ready for you',
          ),
          'type': 'request_accepted',
          'requestId': requestId,
          'pharmacyName': pharmacyTitle,
          'isRead': false,
          'createdAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    });
  }

  Future<void> cancelRequest(String requestId) async {
    await _firestore.collection('requests').doc(requestId).update({
      'status': 'cancelled',
      'cancelledAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<List<AppNotification>> watchUserNotifications(String uid) {
    return _firestore
        .collection('users')
        .doc(uid)
        .collection('notifications')
        .orderBy('createdAt', descending: true)
        .limit(30)
        .snapshots()
        .map(
          (snap) =>
              snap.docs.map((doc) => AppNotification.fromDoc(doc)).toList(),
        );
  }

  Future<void> markNotificationRead(String uid, String notificationId) async {
    await _firestore
        .collection('users')
        .doc(uid)
        .collection('notifications')
        .doc(notificationId)
        .update({'isRead': true});
  }

  Future<void> markAllNotificationsRead(String uid) async {
    final unread = await _firestore
        .collection('users')
        .doc(uid)
        .collection('notifications')
        .where('isRead', isEqualTo: false)
        .get();
    if (unread.docs.isEmpty) return;
    final batch = _firestore.batch();
    for (final doc in unread.docs) {
      batch.update(doc.reference, {'isRead': true});
    }
    await batch.commit();
  }

  Future<void> closeRequest(String requestId) async {
    await _firestore.collection('requests').doc(requestId).update({
      'status': 'closed',
      'closedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> signOut() => FirebaseAuth.instance.signOut();

  Stream<QuerySnapshot<Map<String, dynamic>>> myActiveRequests(
    String patientId,
  ) {
    return _firestore
        .collection('requests')
        .where('patientId', isEqualTo: patientId)
        .where('status', whereIn: ['pending', 'accepted'])
        .snapshots();
  }

  Stream<List<GeoDocumentSnapshot>> nearbyPendingRequests(
    GeoPoint pharmacyLocation,
  ) {
    final collection = GeoCollectionReference<Map<String, dynamic>>(
      _firestore
          .collection('requests')
          .withConverter<Map<String, dynamic>>(
            fromFirestore: (snapshot, _) => snapshot.data() ?? {},
            toFirestore: (data, _) => data,
          ),
    );

    return collection.subscribeWithinWithDistance(
      center: GeoFirePoint(pharmacyLocation),
      radiusInKm: 5,
      field: 'patientGeo',
      strictMode: true,
      geopointFrom: (data) {
        final geo = data['patientGeo'] as Map<String, dynamic>?;
        return geo?['geopoint'] is GeoPoint
            ? geo!['geopoint'] as GeoPoint
            : const GeoPoint(0, 0);
      },
      queryBuilder: (query) => query.where('status', isEqualTo: 'pending'),
    );
  }

  Future<void> deleteAccount() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw Exception(
        AppLocale.text('يرجى تسجيل الدخول أولاً', 'Please sign in first'),
      );
    }

    final uid = user.uid;
    final batch = _firestore.batch();

    final requests = await _firestore
        .collection('requests')
        .where('patientId', isEqualTo: uid)
        .get();
    for (final request in requests.docs) {
      final responses = await request.reference.collection('responses').get();
      for (final response in responses.docs) {
        batch.delete(response.reference);
      }
      batch.delete(request.reference);
    }

    final notifications = await _firestore
        .collection('users')
        .doc(uid)
        .collection('notifications')
        .get();
    for (final notification in notifications.docs) {
      batch.delete(notification.reference);
    }

    batch.delete(_firestore.collection('users').doc(uid));
    await batch.commit();
    await user.delete();
  }
}
