<div align="center">

<img src="assets/images/icon.png" alt="روشتة صريحة - Roshta Logo" width="115" />

# روشتة صريحة — Roshta

**منصة ذكية للربط الفوري بين المرضى وأقرب الصيدليات**  
*Smart real-time platform connecting patients with nearby pharmacies*

<br />

[![Download on Google Play](https://img.shields.io/badge/Google_Play-تحميل_التطبيق_الآن-00C853?style=for-the-badge&logo=google-play&logoColor=white)](https://play.google.com/store/apps/details?id=com.mohamedahmed.roshta)

<br />

![Flutter](https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?style=for-the-badge&logo=dart&logoColor=white)
![Firebase](https://img.shields.io/badge/Firebase-FFCA28?style=for-the-badge&logo=firebase&logoColor=black)
![Riverpod](https://img.shields.io/badge/Riverpod-00B0FF?style=for-the-badge&logo=dart&logoColor=white)
![Shorebird](https://img.shields.io/badge/Shorebird-OTA_Updates-0F172A?style=for-the-badge)
![Android](https://img.shields.io/badge/Platform-Android-3DDC84?style=for-the-badge&logo=android&logoColor=white)
![Arabic RTL](https://img.shields.io/badge/UI-Arabic_RTL-10B981?style=for-the-badge)

<br />

[نبذة عن التطبيق](#about) • [المميزات](#features) • [إدارة البيانات](#data-flow) • [البنية المعمارية](#architecture) • [التقنيات](#tech-stack) • [التشغيل المحلي](#getting-started) • [الروابط](#links)

</div>

---

<a id="about"></a>
## نبذة عن المشروع | About

**روشتة صريحة** هو تطبيق موبايل مبني بـ **Flutter** و **Firebase** لحل مشكلة البحث عن الأدوية الناقصة. يتيح للمريض تصوير الروشتة أو كتابة اسم الدواء وإرساله فوراً لأقرب الصيدليات حسب الموقع الجغرافي، لترد الصيدليات المتوفر لديها الدواء لحظياً مع إمكانية التواصل المباشر أو فتح المسار على خرائط Google.

> **Roshta** is a Flutter & Firebase mobile app that connects patients with nearby pharmacies in real time. Patients can snap a prescription or type medication names, broadcast the request by geolocation, receive instant availability responses, and navigate or contact responding pharmacies directly.

---

<a id="features"></a>
## المميزات الرئيسية | Key Features

| للمريض (Patient) | للصيدلية (Pharmacy) |
| :--- | :--- |
| دخول فوري بضغطة واحدة بدون خطوات تسجيل معقدة | استقبال طلبات الأدوية القريبة لحظياً ومرتّبة حسب المسافة |
| إمكانية ربط البريد الإلكتروني وكلمة المرور اختيارياً لحفظ الحساب واسترجاعه | الرد الفوري بحالة التوافر (متوفر بالكامل / جزئي) مع تفاصيل الأصناف |
| تصوير الروشتة بالكاميرا أو رفعها من المعرض مع ضغط ذكي للصورة | إدارة موقع الصيدلية وبيانات التواصل (واتساب / اتصال / كلاهما) |
| تحديد الموقع عبر GPS أو يدوياً ومتابعة الردود بإشعارات فورية | إشعارات لحظية بالطلبات الجديدة مع صوت وأولوية عالية |
| فتح مسار الصيدلية مباشرة على خرائط Google | قبول الطلب بعملية آمنة (Firestore Transaction) لمنع التكرار |

### مزايا تقنية إضافية
- **Anonymous-First Auth:** توليد معرف فريد (`UID`) فور فتح التطبيق لضمان أسرع تجربة مستخدم مع الحفاظ على قواعد أمان Firestore.
- **تصميم Glassmorphism داكن (RTL):** واجهة عربية بالكامل ومريحة للعين مخصصة لسرعة الاستخدام وقت الطوارئ.
- **تحديثات ذكية:** دعم **Shorebird Code Push** للتحديثات الفورية بجانب **Google Play In-App Updates**.

---

<a id="data-flow"></a>
## آلية تخزين البيانات والأمان | Data Storage & Security

يعتمد التطبيق على **Cloud Firestore** كقاعدة بيانات سحابية لحظية محمية بقواعد أمان (`firestore.rules`) تضمن صلاحيات كل مستخدم ودوره (`patient` / `pharmacy`):

- **`users/{uid}`** — ملفات المرضى والصيدليات، الدور، الموقع الجغرافي، ورمز الإشعارات (`fcmToken`).
- **`users/{uid}/notifications/{notificationId}`** — سجل إشعارات ردود الصيدليات وقبول الطلبات.
- **`requests/{requestId}`** — طلبات الروشتات، الموقع (`patientGeo` via GeoFlutterFire)، الحالة (`pending` / `accepted` / `cancelled` / `closed`)، مع حفظ صورة الروشتة مضغوطة بصيغة `Base64` مباشرة داخل المستند.
- **`requests/{requestId}/responses/{pharmacyId}`** — ردود الصيدليات على كل طلب وتفاصيل التواصل والموقع.
- **`SharedPreferences`** — حفظ التفضيلات الأساسية محلياً على الجهاز.

---

<a id="architecture"></a>
## البنية المعمارية | Project Structure

```text
lib/
├── main.dart                                # نقطة التشغيل والدخول التلقائي وتهيئة الخدمات
├── firebase_options.dart                    # إعدادات الربط مع Firebase
├── core/
│   ├── localization/app_locale.dart         # إعدادات اللغة العربية واتجاه RTL
│   ├── theme/app_theme.dart                 # ألوان وهوية التطبيق الداكنة
│   └── utils/
│       ├── image_helper.dart                # ضغط وفك تشفير صور الروشتات (Base64)
│       └── location_helper.dart             # حساب وتنسيق المسافات الجغرافية
├── domain/
│   └── entities/
│       ├── app_notification.dart            # نموذج بيانات الإشعارات
│       └── user_profile.dart                # نموذج بيانات المريض / الصيدلية
├── data/
│   ├── repositories/app_repository.dart     # التعامل مع Firestore والعمليات اللحظية
│   └── services/
│       ├── notification_service.dart        # FCM والإشعارات المحلية
│       ├── google_play_update_service.dart  # تحديثات Google Play داخل التطبيق
│       └── shorebird_service.dart           # التحديثات الهوائية (OTA)
└── presentation/
    ├── screens/
    │   ├── magic_splash_screen.dart         # شاشة البداية المتحركة
    │   ├── role_screen.dart                 # اختيار الدور واسترجاع الحساب السابق
    │   ├── profile_setup_screen.dart        # إعداد البيانات وربط البريد اختيارياً
    │   ├── patient_screen.dart              # شاشة إرسال ومتابعة الروشتات للمريض
    │   ├── pharmacy_screen.dart             # شاشة استقبال والرد على الطلبات للصيدلية
    │   └── request_details_screen.dart      # تفاصيل الطلب والتوجيه عبر خرائط Google
    └── widgets/
        ├── glass_widgets.dart               # عناصر التصميم الزجاجي الموحّدة
        ├── location_picker_sheet.dart       # نافذة تحديد الموقع
        ├── edit_profile_sheet.dart          # نافذة تعديل البيانات الشخصية
        └── notifications_sheet.dart         # نافذة عرض الإشعارات
```

---

<a id="tech-stack"></a>
## التقنيات والمكتبات المستخدمة | Tech Stack

| الفئة | التقنيات / الحزم |
| :--- | :--- |
| **Framework & Language** | Flutter • Dart (`^3.12.2`) |
| **State Management** | `flutter_riverpod` |
| **Backend & Database** | `firebase_core` • `firebase_auth` • `cloud_firestore` |
| **Notifications** | `firebase_messaging` • `flutter_local_notifications` |
| **Location & Maps** | `geolocator` • `geoflutterfire_plus` • `url_launcher` |
| **Media & Storage** | `image_picker` • `image` • `shared_preferences` |
| **Updates & Release** | `shorebird_code_push` • `in_app_update` |

---

<a id="getting-started"></a>
## التشغيل المحلي | Getting Started

### 1. استنساخ المشروع وتثبيت الحزم
```bash
git clone [https://github.com/mhmdahmdabwsyfsyd-cell/roshta-saria.git](https://github.com/mhmdahmdabwsyfsyd-cell/roshta-saria.git)
cd roshta-saria
flutter pub get
```

### 2. إعداد Firebase
1. أنشئ مشروعاً جديداً على [Firebase Console](https://console.firebase.google.com/).
2. فعّل مزودي تسجيل الدخول: **Anonymous** و **Email/Password** من `Authentication > Sign-in method`.
3. فعّل **Cloud Firestore** وانشر قواعد الأمان الموجودة في ملف `firestore.rules`.
4. حمّل ملف `google-services.json` وضعه في المسار `android/app/google-services.json`.

### 3. التشغيل وبناء نسخة الإنتاج
```bash
# تشغيل محلي للتجربة
flutter run

# بناء حزمة المتجر النهائية
flutter build appbundle --release
```

---

<a id="links"></a>
## الروابط | Links

- **تحميل التطبيق من Google Play:** [روشتة صريحة على Google Play](https://play.google.com/store/apps/details?id=com.mohamedahmed.roshta)
- **المستودع البرمجي:** [roshta-saria on GitHub](https://github.com/mhmdahmdabwsyfsyd-cell/roshta-saria)
- **الإبلاغ عن مشكلة أو اقتراح ميزة:** [GitHub Issues](https://github.com/mhmdahmdabwsyfsyd-cell/roshta-saria/issues)

---

<div align="center">

لو عجبك المشروع متنساش تعمل **Star ⭐** لدعمه  
Made with Flutter & Firebase

</div>
