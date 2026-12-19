import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_locale.dart';
import '../../core/utils/image_helper.dart';

final apiServiceProvider = Provider<ApiService>((ref) => ApiService());

class MedicineSearchResult {
  const MedicineSearchResult({
    required this.brandName,
    required this.genericName,
    this.dosageForm,
    this.route,
    this.purpose,
    this.manufacturer,
  });

  final String brandName;
  final String genericName;
  final String? dosageForm;
  final String? route;
  final String? purpose;
  final String? manufacturer;

  String get displayTitle {
    if (brandName.isNotEmpty &&
        genericName.isNotEmpty &&
        brandName.toLowerCase() != genericName.toLowerCase()) {
      return '$brandName ($genericName)';
    }
    return brandName.isNotEmpty ? brandName : genericName;
  }
}

class ApiService {
  ApiService({HttpClient? httpClient})
    : _httpClient = httpClient ?? HttpClient();

  final HttpClient _httpClient;

  static const Duration _timeout = Duration(seconds: 15);

  /// 1) Reverse Geocoding API (OpenStreetMap Nominatim)
  /// يحوّل إحداثيات الـ GPS إلى عنوان مقروء تلقائياً بدون الحاجة إلى API Key
  Future<String?> reverseGeocode({
    required double latitude,
    required double longitude,
  }) async {
    final lang = AppLocale.isArabic ? 'ar,en' : 'en';
    final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
      'format': 'jsonv2',
      'lat': latitude.toString(),
      'lon': longitude.toString(),
      'zoom': '18',
      'addressdetails': '1',
      'accept-language': lang,
    });

    final request = await _httpClient.getUrl(uri).timeout(_timeout);
    request.headers.set(
      HttpHeaders.userAgentHeader,
      'DawaNearPharmacyApp/1.0 (contact@dawanear.app)',
    );
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');

    final response = await request.close().timeout(_timeout);
    final body = await response.transform(utf8.decoder).join().timeout(_timeout);

    if (response.statusCode != 200) {
      throw Exception(
        AppLocale.text(
          'تعذر جلب العنوان من خدمة الخرائط (${response.statusCode})',
          'Failed to fetch address from map service (${response.statusCode})',
        ),
      );
    }

    final data = jsonDecode(body) as Map<String, dynamic>;
    final address = data['address'];
    if (address is Map<String, dynamic>) {
      final parts = <String>[
        if (address['road'] != null) address['road'].toString(),
        if (address['neighbourhood'] != null)
          address['neighbourhood'].toString()
        else if (address['suburb'] != null)
          address['suburb'].toString(),
        if (address['city'] != null)
          address['city'].toString()
        else if (address['town'] != null)
          address['town'].toString()
        else if (address['village'] != null)
          address['village'].toString(),
        if (address['state'] != null) address['state'].toString(),
      ];

      final uniqueParts = <String>[];
      for (final part in parts) {
        final trimmed = part.trim();
        if (trimmed.isNotEmpty && !uniqueParts.contains(trimmed)) {
          uniqueParts.add(trimmed);
        }
      }
      if (uniqueParts.isNotEmpty) {
        return uniqueParts.take(3).join('، ');
      }
    }

    final displayName = data['display_name']?.toString().trim();
    if (displayName != null && displayName.isNotEmpty) {
      return displayName;
    }
    return null;
  }

  /// 2-A) Medicine Search API (OpenFDA Drug Label API)
  /// يبحث عن الأدوية بالاسم التجاري أو المادة الفعالة مجاناً وبدون API Key
  Future<List<MedicineSearchResult>> searchMedicines(String query) async {
    final cleaned = query.trim();
    if (cleaned.length < 2) return const [];

    final safeQuery = cleaned.replaceAll('"', '').trim();
    final exactUri = Uri.https('api.fda.gov', '/drug/label.json', {
      'search':
          'openfda.brand_name:"$safeQuery" OR openfda.generic_name:"$safeQuery"',
      'limit': '8',
    });

    List<MedicineSearchResult> results = await _fetchOpenFda(exactUri);
    if (results.isEmpty) {
      final wildcardUri = Uri.https('api.fda.gov', '/drug/label.json', {
        'search':
            'openfda.brand_name:$safeQuery* OR openfda.generic_name:$safeQuery*',
        'limit': '8',
      });
      results = await _fetchOpenFda(wildcardUri);
    }
    return results;
  }

  Future<List<MedicineSearchResult>> _fetchOpenFda(Uri uri) async {
    final request = await _httpClient.getUrl(uri).timeout(_timeout);
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');

    final response = await request.close().timeout(_timeout);
    final body = await response.transform(utf8.decoder).join().timeout(_timeout);

    if (response.statusCode == 404) {
      return const [];
    }
    if (response.statusCode != 200) {
      throw Exception(
        AppLocale.text(
          'تعذر البحث في قاعدة بيانات الأدوية (${response.statusCode})',
          'Medicine database search failed (${response.statusCode})',
        ),
      );
    }

    final decoded = jsonDecode(body) as Map<String, dynamic>;
    final rawResults = decoded['results'];
    if (rawResults is! List) return const [];

    final seen = <String>{};
    final items = <MedicineSearchResult>[];

    for (final entry in rawResults) {
      if (entry is! Map<String, dynamic>) continue;
      final openfda = entry['openfda'];
      if (openfda is! Map<String, dynamic>) continue;

      final brand = _firstString(openfda['brand_name']);
      final generic = _firstString(openfda['generic_name']);
      if (brand.isEmpty && generic.isEmpty) continue;

      final key = '${brand.toLowerCase()}|${generic.toLowerCase()}';
      if (!seen.add(key)) continue;

      final dosageForm = _firstString(openfda['dosage_form']);
      final route = _firstString(openfda['route']);
      final manufacturer = _firstString(openfda['manufacturer_name']);
      final purposeRaw =
          _firstString(entry['purpose']).isNotEmpty
              ? _firstString(entry['purpose'])
              : _firstString(entry['indications_and_usage']);

      items.add(
        MedicineSearchResult(
          brandName: brand,
          genericName: generic,
          dosageForm: dosageForm.isEmpty ? null : dosageForm,
          route: route.isEmpty ? null : route,
          manufacturer: manufacturer.isEmpty ? null : manufacturer,
          purpose: _truncate(purposeRaw, 140),
        ),
      );
    }
    return items;
  }

  /// 2-B) Prescription OCR API (OCR.space REST API)
  /// يستخرج النص وأسماء الأدوية من صورة الروشتة تلقائياً
  /// ملاحظة: المفتاح 'helloworld' مخصص للتجربة المجانية، ويمكنك استبداله بمفتاح مجاني خاص بك من ocr.space
  Future<String> extractTextFromPrescription(
    File imageFile, {
    String apiKey = 'K8719537088517388957',
  }) async {
    final base64Image = await ImageHelper.compressAndEncode(imageFile);
    final uri = Uri.https('api.ocr.space', '/parse/image');

    final request = await _httpClient
        .postUrl(uri)
        .timeout(const Duration(seconds: 25));
    request.headers.set('apikey', apiKey);
    request.headers.set(
      HttpHeaders.contentTypeHeader,
      'application/x-www-form-urlencoded; charset=utf-8',
    );

    final formBody = <String, String>{
      'base64Image': 'data:image/jpeg;base64,$base64Image',
      'language': 'eng',
      'isOverlayRequired': 'false',
      'detectOrientation': 'true',
      'scale': 'true',
      'OCREngine': '2',
    };

    final encodedForm = formBody.entries
        .map(
          (e) =>
              '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}',
        )
        .join('&');

    request.write(encodedForm);

    final response = await request.close().timeout(const Duration(seconds: 25));
    final body = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 25));

    if (response.statusCode != 200) {
      throw Exception(
        AppLocale.text(
          'تعذر تحليل صورة الروشتة (${response.statusCode})',
          'Failed to scan prescription (${response.statusCode})',
        ),
      );
    }

    final decoded = jsonDecode(body) as Map<String, dynamic>;
    final isErrored = decoded['IsErroredOnProcessing'] == true;
    if (isErrored) {
      final errorMsg = decoded['ErrorMessage']?.toString() ?? '';
      throw Exception(
        errorMsg.isNotEmpty
            ? errorMsg
            : AppLocale.text(
                'لم يتمكن المحرك من قراءة النص في الصورة',
                'Could not extract text from the image',
              ),
      );
    }

    final parsedResults = decoded['ParsedResults'];
    if (parsedResults is! List || parsedResults.isEmpty) {
      return '';
    }

    final first = parsedResults.first;
    if (first is! Map<String, dynamic>) return '';

    final rawText = first['ParsedText']?.toString() ?? '';
    return rawText
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .join('\n');
  }

  String _firstString(dynamic value) {
    if (value is List && value.isNotEmpty) {
      return value.first?.toString().trim() ?? '';
    }
    if (value is String) return value.trim();
    return '';
  }

  String? _truncate(String value, int maxLength) {
    if (value.isEmpty) return null;
    final normalized = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.length <= maxLength) return normalized;
    return '${normalized.substring(0, maxLength).trim()}...';
  }
}
