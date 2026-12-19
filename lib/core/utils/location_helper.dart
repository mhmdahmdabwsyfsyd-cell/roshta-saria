import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';

import '../localization/app_locale.dart';

class LocationHelper {
  const LocationHelper._();

  static double distanceInKm(GeoPoint from, GeoPoint to) {
    final meters = Geolocator.distanceBetween(
      from.latitude,
      from.longitude,
      to.latitude,
      to.longitude,
    );
    return meters / 1000.0;
  }

  static String formatDistance(double km) {
    if (km < 1.0) {
      final meters = (km * 1000).round();
      return AppLocale.text('$meters متر', '$meters m');
    }
    return AppLocale.text(
      '${km.toStringAsFixed(1)} كم',
      '${km.toStringAsFixed(1)} km',
    );
  }

  static String formatCoords(GeoPoint point) {
    return '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}';
  }

  static String priorityTierLabel(double km) {
    if (km <= 2.0) return AppLocale.text('قريبة جداً', 'Very close');
    if (km <= 5.0) return AppLocale.text('مجاورة لك', 'Nearby');
    return AppLocale.text('متاحة', 'Available');
  }

  static GeoPoint? parseLocationInput(String rawInput) {
    final text = rawInput.trim();
    if (text.isEmpty) return null;

    final dataPinMatch = RegExp(
      r'!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)',
    ).firstMatch(text);
    if (dataPinMatch != null) {
      final lat = double.tryParse(dataPinMatch.group(1)!);
      final lng = double.tryParse(dataPinMatch.group(2)!);
      if (_isValidLatLng(lat, lng)) return GeoPoint(lat!, lng!);
    }

    final generalMatch = RegExp(
      r'(-?\d{1,2}\.\d+)\s*[,،\s]\s*(-?\d{1,3}\.\d+)',
    ).firstMatch(text);
    if (generalMatch != null) {
      final lat = double.tryParse(generalMatch.group(1)!);
      final lng = double.tryParse(generalMatch.group(2)!);
      if (_isValidLatLng(lat, lng)) return GeoPoint(lat!, lng!);
    }

    return null;
  }

  static bool _isValidLatLng(double? lat, double? lng) {
    if (lat == null || lng == null) return false;
    return lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180;
  }

  static String formatTimeAgo(Timestamp? timestamp) {
    if (timestamp == null) return AppLocale.text('الآن', 'Just now');
    final diff = DateTime.now().difference(timestamp.toDate());
    if (diff.inSeconds < 60) return AppLocale.text('الآن', 'Just now');
    if (diff.inMinutes < 60) {
      return AppLocale.text(
        'منذ ${diff.inMinutes} دقيقة',
        '${diff.inMinutes}m ago',
      );
    }
    if (diff.inHours < 24) {
      return AppLocale.text(
        'منذ ${diff.inHours} ساعة',
        '${diff.inHours}h ago',
      );
    }
    return AppLocale.text('منذ ${diff.inDays} يوم', '${diff.inDays}d ago');
  }
}