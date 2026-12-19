import 'package:flutter/material.dart';

class AppLocale {
  static final ValueNotifier<Locale> notifier = ValueNotifier(
    const Locale('ar'),
  );

  static Locale get current => const Locale('ar');

  static bool get isArabic => true;

  static TextDirection get direction => TextDirection.rtl;

  static TextAlign get startAlign => TextAlign.right;

  static Future<void> init() async {
    notifier.value = const Locale('ar');
  }

  static String text(String arabic, String english) {
    return arabic;
  }

  static String get appName => 'روشتة صريحة';
  static String get signOut => 'تسجيل الخروج';
  static String get deleteAccount => 'حذف الحساب والبيانات';
  static String get emailLabel => 'البريد الإلكتروني (Gmail)';
  static String get passwordLabel => 'كلمة المرور';
  static String get signIn => 'تسجيل الدخول';
  static String get createAccount => 'إنشاء الحساب';
  static String get setupAccount => 'إعداد الحساب';
  static String get patient => 'مريض';
  static String get pharmacy => 'صيدلية';
  static String get save => 'حفظ التعديلات';
}