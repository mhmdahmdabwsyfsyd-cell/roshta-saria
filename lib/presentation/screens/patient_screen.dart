import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/localization/app_locale.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/image_helper.dart';
import '../../core/utils/location_helper.dart';
import '../../data/services/api_service.dart';
import '../../domain/entities/app_notification.dart';
import '../../domain/entities/user_profile.dart';
import '../../main.dart';
import '../widgets/edit_profile_sheet.dart';
import '../widgets/glass_widgets.dart';
import '../widgets/location_picker_sheet.dart';
import '../widgets/notifications_sheet.dart';
import 'request_details_screen.dart';

class PatientScreen extends ConsumerStatefulWidget {
  const PatientScreen({super.key, required this.profile});

  final UserProfile profile;

  @override
  ConsumerState<PatientScreen> createState() => _PatientScreenState();
}

class _PatientScreenState extends ConsumerState<PatientScreen> {
  final _picker = ImagePicker();
  final _medicineController = TextEditingController();
  final _noteController = TextEditingController();
  final Map<String, Uint8List> _decodedImages = {};
  final Set<String> _failedImages = {};
  final Set<String> _seenResponseIds = {};
  final Set<String> _initializedResponseStreams = {};
  final Map<String, StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>
  _responseSubscriptions = {};
  final Map<String, Stream<QuerySnapshot<Map<String, dynamic>>>>
  _responseCountStreams = {};

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
  _requestsSubscription;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _myRequestsStream;
  late Stream<List<AppNotification>> _notificationsStream;

  File? _image;
  GeoPoint? _overrideLocation;
  String? _overrideLocationLabel;
  bool _loading = false;
  bool _scanningOcr = false;
  bool _searchingMedicine = false;

  @override
  void initState() {
    super.initState();
    final repo = ref.read(appRepositoryProvider);
    _myRequestsStream = repo.myActiveRequests(widget.profile.uid);
    _notificationsStream = repo.watchUserNotifications(widget.profile.uid);
    _requestsSubscription = _myRequestsStream.listen(_watchResponseStreams);

    Future.microtask(() {
      ref
          .read(notificationServiceProvider)
          .saveTokenAndListen(widget.profile.uid, role: 'patient');
    });
  }

  void _watchResponseStreams(QuerySnapshot<Map<String, dynamic>> snapshot) {
    final activeIds = snapshot.docs.map((doc) => doc.id).toSet();
    for (final entry in _responseSubscriptions.entries.toList()) {
      if (!activeIds.contains(entry.key)) {
        entry.value.cancel();
        _responseSubscriptions.remove(entry.key);
        _initializedResponseStreams.remove(entry.key);
        _responseCountStreams.remove(entry.key);
      }
    }

    for (final doc in snapshot.docs) {
      if (_responseSubscriptions.containsKey(doc.id)) continue;
      _responseSubscriptions[doc.id] = doc.reference
          .collection('responses')
          .snapshots()
          .listen((responses) => _handleResponses(doc.id, responses));
    }
  }

  void _handleResponses(
    String requestId,
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    if (!_initializedResponseStreams.contains(requestId)) {
      _initializedResponseStreams.add(requestId);
      for (final doc in snapshot.docs) {
        _seenResponseIds.add('${requestId}_${doc.id}');
      }
      return;
    }

    for (final change in snapshot.docChanges) {
      if (change.type != DocumentChangeType.added) continue;
      final key = '${requestId}_${change.doc.id}';
      if (_seenResponseIds.contains(key)) continue;
      _seenResponseIds.add(key);

      final data = change.doc.data();
      final pharmacyName =
          data?['pharmacyName']?.toString() ??
          AppLocale.text('إحدى الصيدليات', 'A nearby pharmacy');
      final isFull = data?['availability'] == 'full';
      final statusMsg = isFull
          ? AppLocale.text(
              'الدواء متاح بالكامل في $pharmacyName',
              'Full items available at $pharmacyName',
            )
          : AppLocale.text(
              '$pharmacyName ردت بتوفر أجزاء من الروشتة',
              '$pharmacyName replied with partial availability',
            );

      ref
          .read(notificationServiceProvider)
          .showLocalAlert(
            title: AppLocale.text(
              'رد جديد على روشتتك',
              'New reply on your prescription',
            ),
            body: AppLocale.text(
              '$statusMsg - اضغط لعرض التفاصيل والتواصل',
              '$statusMsg - Tap to view details and contact',
            ),
            payloadData: {'type': 'pharmacy_reply', 'requestId': requestId},
          );

      if (!mounted) continue;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(statusMsg, textDirection: AppLocale.direction),
          action: SnackBarAction(
            label: AppLocale.text('عرض الرد', 'View reply'),
            textColor: AppColors.softMint,
            onPressed: () {
              if (!mounted) return;
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => RequestDetailsScreen(
                    requestId: requestId,
                    patientProfile: widget.profile,
                  ),
                ),
              );
            },
          ),
        ),
      );
    }
  }

  Uint8List? _getDecodedImage(String requestId, String base64) {
    if (_decodedImages.containsKey(requestId)) return _decodedImages[requestId];
    if (_failedImages.contains(requestId)) return null;
    try {
      final bytes = ImageHelper.decodeSafely(base64);
      _decodedImages[requestId] = bytes;
      return bytes;
    } catch (_) {
      _failedImages.add(requestId);
      return null;
    }
  }

  @override
  void dispose() {
    _requestsSubscription?.cancel();
    for (final subscription in _responseSubscriptions.values) {
      subscription.cancel();
    }
    _medicineController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message, textDirection: AppLocale.direction)),
    );
  }

  Future<void> _pick(ImageSource source) async {
    final picked = await _picker.pickImage(
      source: source,
      imageQuality: 82,
      maxWidth: 1600,
      maxHeight: 1600,
    );
    if (picked != null && mounted) {
      setState(() => _image = File(picked.path));
    }
  }

  Future<void> _scanPrescriptionOcr() async {
    final image = _image;
    if (image == null || _scanningOcr) return;

    setState(() => _scanningOcr = true);
    try {
      final extractedText = await ref
          .read(apiServiceProvider)
          .extractTextFromPrescription(image);
      if (!mounted) return;

      if (extractedText.trim().isEmpty) {
        _message(
          AppLocale.text(
            'لم يتم العثور على نص واضح في صورة الروشتة',
            'No clear text was detected in the prescription image',
          ),
        );
        return;
      }

      setState(() {
        final existing = _noteController.text.trim();
        _noteController.text = existing.isEmpty
            ? extractedText
            : '$existing\n$extractedText';
      });

      _message(
        AppLocale.text(
          'تم استخراج نص الروشتة وإضافته للملاحظات بنجاح',
          'Prescription text extracted and added to notes',
        ),
      );
    } catch (e) {
      _message(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _scanningOcr = false);
    }
  }

  Future<void> _searchMedicine() async {
    final query = _medicineController.text.trim();
    if (query.length < 2) {
      _message(
        AppLocale.text(
          'اكتب حرفين على الأقل من اسم الدواء بالإنجليزية للبحث',
          'Enter at least 2 characters of the medicine name to search',
        ),
      );
      return;
    }

    setState(() => _searchingMedicine = true);
    try {
      final results = await ref.read(apiServiceProvider).searchMedicines(query);
      if (!mounted) return;

      if (results.isEmpty) {
        _message(
          AppLocale.text(
            'لم يتم العثور على نتائج مطابقة لهذا الاسم',
            'No matching medicines found for this query',
          ),
        );
        return;
      }

      final selected = await showModalBottomSheet<MedicineSearchResult>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) => _MedicineSearchResultsSheet(results: results),
      );

      if (selected != null && mounted) {
        setState(() {
          final formSuffix = selected.dosageForm != null
              ? ' - ${selected.dosageForm}'
              : '';
          _medicineController.text = '${selected.displayTitle}$formSuffix';
        });
      }
    } catch (e) {
      _message(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _searchingMedicine = false);
    }
  }

  Future<void> _changeRequestLocation() async {
    final activePoint = _overrideLocation ?? widget.profile.location;
    final activeLabel = _overrideLocationLabel ?? widget.profile.locationLabel;

    final result = await showLocationPickerSheet(
      context: context,
      initialLocation: activePoint,
      initialLabel: activeLabel,
      title: AppLocale.text(
        'تحديد موقع استلام الدواء',
        'Set delivery or pickup location',
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _overrideLocation = result.location;
        _overrideLocationLabel = result.locationLabel;
      });
      await ref
          .read(appRepositoryProvider)
          .updateUserLocation(
            uid: widget.profile.uid,
            location: result.location,
            locationLabel: result.locationLabel,
          );
      _message(
        AppLocale.text(
          'تم تحديث موقعك بنجاح',
          'Your location was updated successfully',
        ),
      );
    }
  }

  Future<void> _send() async {
    final image = _image;
    if (image == null) {
      _message(
        AppLocale.text(
          'اختر صورة الروشتة أولاً',
          'Please select a prescription image first',
        ),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      final combinedNote = [
        _medicineController.text.trim(),
        _noteController.text.trim(),
      ].where((part) => part.isNotEmpty).join(' - ');

      final requestId = await ref
          .read(appRepositoryProvider)
          .createRequest(
            image: image,
            note: combinedNote,
            patient: widget.profile,
            customLocation: _overrideLocation,
            customLocationLabel: _overrideLocationLabel,
          );
      if (!mounted) return;
      setState(() {
        _image = null;
        _medicineController.clear();
        _noteController.clear();
      });
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => RequestDetailsScreen(
            requestId: requestId,
            patientProfile: widget.profile,
          ),
        ),
      );
    } catch (error) {
      _message(error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _logout() async {
    await ref.read(notificationServiceProvider).unsubscribePharmacy();
    await ref.read(appRepositoryProvider).signOut();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> _getResponseStream(
    DocumentReference<Map<String, dynamic>> requestReference,
  ) {
    return _responseCountStreams.putIfAbsent(
      requestReference.id,
      () => requestReference.collection('responses').snapshots(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activePoint = _overrideLocation ?? widget.profile.location;
    final activeLabel = _overrideLocationLabel ?? widget.profile.locationLabel;

    return GlassScaffold(
      appBar: AppBar(
        title: Text(AppLocale.appName),
        leading: IconButton(
          onPressed: () =>
              showEditProfileSheet(context: context, profile: widget.profile),
          tooltip: AppLocale.text(
            'تعديل الملف والموقع',
            'Edit profile and location',
          ),
          icon: const Icon(Icons.manage_accounts_outlined),
        ),
        actions: [
          StreamBuilder<List<AppNotification>>(
            stream: _notificationsStream,
            builder: (context, snapshot) {
              final unreadCount = (snapshot.data ?? [])
                  .where((n) => !n.isRead)
                  .length;
              return Stack(
                alignment: Alignment.center,
                children: [
                  IconButton(
                    onPressed: () => showNotificationsSheet(
                      context: context,
                      profile: widget.profile,
                    ),
                    tooltip: AppLocale.text(
                      'الإشعارات والرسائل',
                      'Notifications and messages',
                    ),
                    icon: const Icon(Icons.notifications_outlined),
                  ),
                  if (unreadCount > 0)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.dangerRose,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$unreadCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          IconButton(
            onPressed: _logout,
            tooltip: AppLocale.signOut,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GlassContainer(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.primaryEmerald.withValues(
                                alpha: 0.16,
                              ),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.health_and_safety_rounded,
                              color: AppColors.softMint,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppLocale.text(
                                    'أهلاً بك، ${widget.profile.fullName}',
                                    'Welcome, ${widget.profile.fullName}',
                                  ),
                                  style: const TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  AppLocale.text(
                                    'صوّر روشتتك لتصل فوراً لأقرب الصيدليات',
                                    'Snap your prescription to reach nearby pharmacies instantly',
                                  ),
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.location_on_rounded,
                              color: AppColors.clinicalBlue,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                activePoint == null
                                    ? AppLocale.text(
                                        'سيتم تحديد موقعك تلقائياً عبر GPS عند الإرسال',
                                        'Your location will be detected via GPS when sending',
                                      )
                                    : (activeLabel?.isNotEmpty == true
                                          ? activeLabel!
                                          : AppLocale.text(
                                              'الموقع المحدد: ${LocationHelper.formatCoords(activePoint)}',
                                              'Selected location: ${LocationHelper.formatCoords(activePoint)}',
                                            )),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            InkWell(
                              onTap: _changeRequestLocation,
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.clinicalBlue.withValues(
                                    alpha: 0.18,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  AppLocale.text(
                                    'تعديل الموقع',
                                    'Edit location',
                                  ),
                                  style: const TextStyle(
                                    color: AppColors.clinicalBlue,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                GlassContainer(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.add_a_photo_outlined,
                            color: AppColors.softMint,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            AppLocale.text(
                              'إرسال روشتة جديدة',
                              'Send a new prescription',
                            ),
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: AspectRatio(
                          aspectRatio: 1.45,
                          child: _image == null
                              ? InkWell(
                                  onTap: () => _pick(ImageSource.camera),
                                  child: Container(
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.04,
                                      ),
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: AppColors.primaryEmerald
                                            .withValues(alpha: 0.30),
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.document_scanner_rounded,
                                          size: 54,
                                          color: AppColors.softMint,
                                        ),
                                        const SizedBox(height: 10),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                          ),
                                          child: Text(
                                            AppLocale.text(
                                              'التقط صورة واضحة للروشتة أو اخترها من المعرض',
                                              'Take a clear photo of your prescription or pick from gallery',
                                            ),
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              color: AppColors.textSecondary,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                              : Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Image.file(_image!, fit: BoxFit.contain),
                                    Positioned(
                                      top: 8,
                                      left: 8,
                                      child: IconButton.filled(
                                        onPressed: () =>
                                            setState(() => _image = null),
                                        style: IconButton.styleFrom(
                                          backgroundColor: Colors.black54,
                                        ),
                                        icon: const Icon(
                                          Icons.close_rounded,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: GlassButton(
                              label: AppLocale.text('الكاميرا', 'Camera'),
                              icon: Icons.photo_camera_rounded,
                              height: 48,
                              onPressed: () => _pick(ImageSource.camera),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: GlassButton(
                              label: AppLocale.text('المعرض', 'Gallery'),
                              icon: Icons.photo_library_rounded,
                              color: AppColors.royalSapphire,
                              height: 48,
                              onPressed: () => _pick(ImageSource.gallery),
                            ),
                          ),
                        ],
                      ),
                      if (_image != null) ...[
                        const SizedBox(height: 10),
                        GlassButton(
                          label: AppLocale.text(
                            'قراءة الروشتة تلقائياً (OCR)',
                            'Scan prescription text (OCR)',
                          ),
                          icon: Icons.document_scanner_outlined,
                          color: AppColors.clinicalBlue,
                          height: 46,
                          loading: _scanningOcr,
                          onPressed: _scanPrescriptionOcr,
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: GlassTextField(
                              controller: _medicineController,
                              label: AppLocale.text(
                                'اسم الدواء (أو ابحث في قاعدة الأدوية)',
                                'Medication name (or search drug database)',
                              ),
                              hint: AppLocale.text(
                                'مثال: Panadol أو Amoxicillin',
                                'Example: Panadol or Amoxicillin',
                              ),
                              icon: Icons.medication_outlined,
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            onPressed: _searchingMedicine ? null : _searchMedicine,
                            tooltip: AppLocale.text(
                              'بحث في قاعدة الأدوية (OpenFDA)',
                              'Search OpenFDA drug database',
                            ),
                            style: IconButton.styleFrom(
                              backgroundColor: AppColors.clinicalBlue.withValues(
                                alpha: 0.22,
                              ),
                              foregroundColor: AppColors.clinicalBlue,
                              minimumSize: const Size(54, 54),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(
                                  color: AppColors.clinicalBlue.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                              ),
                            ),
                            icon: _searchingMedicine
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.clinicalBlue,
                                    ),
                                  )
                                : const Icon(Icons.search_rounded, size: 24),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      GlassTextField(
                        controller: _noteController,
                        label: AppLocale.text(
                          'ملاحظة للصيدلي أو نص الروشتة',
                          'Note for pharmacist or scanned text',
                        ),
                        hint: AppLocale.text(
                          'مثال: أحتاج بديل مصري أو تركيز محدد',
                          'Example: Specific concentration or local alternative',
                        ),
                        icon: Icons.note_alt_outlined,
                        maxLines: 3,
                      ),
                      const SizedBox(height: 14),
                      GlassButton(
                        label: AppLocale.text(
                          'إرسال لكل الصيدليات الآن',
                          'Send to all nearby pharmacies now',
                        ),
                        icon: Icons.send_rounded,
                        loading: _loading,
                        onPressed: _send,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    const Icon(
                      Icons.receipt_long_rounded,
                      color: AppColors.clinicalBlue,
                      size: 21,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      AppLocale.text(
                        'روشتاتي النشطة',
                        'My active prescriptions',
                      ),
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 18.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _myRequestsStream,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const GlassContainer(
                        padding: EdgeInsets.all(20),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: AppColors.primaryEmerald,
                          ),
                        ),
                      );
                    }
                    if (snapshot.hasError) {
                      return GlassContainer(
                        padding: const EdgeInsets.all(18),
                        child: Text(
                          AppLocale.text(
                            'تعذر تحميل روشتاتك النشطة حالياً',
                            'Could not load your active prescriptions right now',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      );
                    }
                    final requests = [...(snapshot.data?.docs ?? [])];
                    requests.sort((a, b) {
                      final aCreated = a.data()['createdAt'];
                      final bCreated = b.data()['createdAt'];
                      final aTime = aCreated is Timestamp
                          ? aCreated.millisecondsSinceEpoch
                          : 0;
                      final bTime = bCreated is Timestamp
                          ? bCreated.millisecondsSinceEpoch
                          : 0;
                      return bTime.compareTo(aTime);
                    });

                    if (requests.isEmpty) {
                      return GlassContainer(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          AppLocale.text(
                            'لا توجد روشتات نشطة حالياً. أرسل روشتتك بالأعلى وستظهر ردود الصيدليات هنا فوراً.',
                            'No active prescriptions right now. Send your prescription above and pharmacy replies will appear here immediately.',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            height: 1.5,
                          ),
                        ),
                      );
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: requests.map((doc) {
                        final data = doc.data();
                        final note = data['note']?.toString() ?? '';
                        final base64 = data['imageBase64']?.toString() ?? '';
                        final createdAt = data['createdAt'] is Timestamp
                            ? data['createdAt'] as Timestamp
                            : null;
                        final bytes = _getDecodedImage(doc.id, base64);

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: GlassContainer(
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => RequestDetailsScreen(
                                    requestId: doc.id,
                                    patientProfile: widget.profile,
                                  ),
                                ),
                              );
                            },
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: SizedBox(
                                    width: 84,
                                    height: 84,
                                    child: bytes == null
                                        ? Container(
                                            color: Colors.white10,
                                            alignment: Alignment.center,
                                            child: const Icon(
                                              Icons
                                                  .image_not_supported_outlined,
                                              color: AppColors.textMuted,
                                            ),
                                          )
                                        : Image.memory(
                                            bytes,
                                            fit: BoxFit.cover,
                                          ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              note.isNotEmpty
                                                  ? note
                                                  : AppLocale.text(
                                                      'روشتة مرسلة',
                                                      'Sent prescription',
                                                    ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: AppColors.textPrimary,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 15,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            LocationHelper.formatTimeAgo(
                                              createdAt,
                                            ),
                                            style: const TextStyle(
                                              color: AppColors.textMuted,
                                              fontSize: 11.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      StreamBuilder<
                                        QuerySnapshot<Map<String, dynamic>>
                                      >(
                                        stream: _getResponseStream(
                                          doc.reference,
                                        ),
                                        builder: (context, responseSnapshot) {
                                          final count =
                                              responseSnapshot
                                                  .data
                                                  ?.docs
                                                  .length ??
                                              0;
                                          final hasResponses = count > 0;
                                          return Row(
                                            children: [
                                              Expanded(
                                                child: StatusBadge(
                                                  label: hasResponses
                                                      ? AppLocale.text(
                                                          'ردت $count صيدلية - اضغط للمتابعة',
                                                          '$count pharmacies replied - Tap to view',
                                                        )
                                                      : AppLocale.text(
                                                          'في انتظار رد الصيدليات...',
                                                          'Waiting for pharmacy replies...',
                                                        ),
                                                  color: hasResponses
                                                      ? AppColors.primaryEmerald
                                                      : AppColors.textMuted,
                                                  icon: hasResponses
                                                      ? Icons
                                                            .check_circle_rounded
                                                      : Icons
                                                            .hourglass_top_rounded,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Icon(
                                                AppLocale.isArabic
                                                    ? Icons.chevron_left_rounded
                                                    : Icons
                                                          .chevron_right_rounded,
                                                color: AppColors.textMuted,
                                              ),
                                            ],
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MedicineSearchResultsSheet extends StatelessWidget {
  const _MedicineSearchResultsSheet({required this.results});

  final List<MedicineSearchResult> results;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.72,
      ),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          Container(
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              AppLocale.text(
                'نتائج البحث من قاعدة OpenFDA',
                'OpenFDA Drug Search Results',
              ),
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              itemCount: results.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = results[index];
                return GlassContainer(
                  padding: const EdgeInsets.all(14),
                  borderRadius: 18,
                  onTap: () => Navigator.of(context).pop(item),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.medication_rounded,
                            color: AppColors.softMint,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              item.displayTitle,
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (item.dosageForm != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.clinicalBlue.withValues(
                                  alpha: 0.18,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                item.dosageForm!,
                                style: const TextStyle(
                                  color: AppColors.clinicalBlue,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (item.purpose != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          item.purpose!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}