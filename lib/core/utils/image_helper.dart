import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../localization/app_locale.dart';

class ImageHelper {
  static const int maxDimension = 1024;
  static const int maxBase64Bytes = 700 * 1024;

  static Future<String> compressAndEncode(File file) async {
    final source = await file.readAsBytes();
    img.Image? decoded = img.decodeImage(source);
    if (decoded == null) {
      throw Exception(
        AppLocale.text(
          'تعذر قراءة صورة الروشتة',
          'Could not read the prescription image',
        ),
      );
    }

    decoded = img.bakeOrientation(decoded);
    var quality = 60;
    var maxSize = maxDimension;

    for (var attempt = 0; attempt < 6; attempt++) {
      final width = decoded.width;
      final height = decoded.height;
      img.Image resized = decoded;
      if (width > maxSize || height > maxSize) {
        resized = img.copyResize(
          decoded,
          width: width >= height ? maxSize : null,
          height: height > width ? maxSize : null,
          interpolation: img.Interpolation.linear,
        );
      }

      final jpeg = img.encodeJpg(resized, quality: quality);
      final encoded = base64Encode(jpeg);
      if (encoded.length <= maxBase64Bytes) return encoded;

      quality -= 10;
      maxSize = (maxSize * 0.85).round();
      if (quality < 30) quality = 30;
    }

    throw Exception(
      AppLocale.text(
        'حجم صورة الروشتة كبير جدًا، يرجى اختيار صورة أوضح وبحجم أصغر',
        'Prescription image is too large, please choose a smaller clear photo',
      ),
    );
  }

  static Uint8List decodeSafely(String encoded) {
    if (encoded.isEmpty) {
      throw FormatException(
        AppLocale.text('بيانات الصورة فارغة', 'Image data is empty'),
      );
    }
    final normalized = encoded.trim().replaceFirst(
      RegExp(r'^data:image/[^;]+;base64,'),
      '',
    );
    final bytes = base64Decode(normalized);
    if (bytes.isEmpty || img.decodeImage(bytes) == null) {
      throw FormatException(
        AppLocale.text('بيانات الصورة غير صالحة', 'Invalid image data'),
      );
    }
    return bytes;
  }
}