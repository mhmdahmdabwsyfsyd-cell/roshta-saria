import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_locale.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/image_helper.dart';
import '../../core/utils/location_helper.dart';
import '../../domain/entities/user_profile.dart';
import '../../main.dart';
import '../widgets/edit_profile_sheet.dart';
import '../widgets/glass_widgets.dart';

class PharmacyScreen extends ConsumerStatefulWidget {
  const PharmacyScreen({super.key, required this.profile});

  final UserProfile profile;

  @override
  ConsumerState<PharmacyScreen> createState() => _PharmacyScreenState();
}

class _PharmacyScreenState extends ConsumerState<PharmacyScreen> {
  final Map<String, Uint8List> _decodedImages = {};
  final Set<String> _failedImages = {};
  final Set<String> _seenRequestIds = {};
  bool _initialSnapshotHandled = false;

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _requestsStream;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _alertSubscription;

  String _sortMode = 'nearest';

  @override
  void initState() {
    super.initState();
    _requestsStream = ref.read(appRepositoryProvider).activeRequests();
    _alertSubscription = _requestsStream.listen(_handleIncomingRequestsAlert);

    Future.microtask(() async {
      await ref
          .read(notificationServiceProvider)
          .saveTokenAndListen(widget.profile.uid, role: 'pharmacy');
    });
  }

  void _handleIncomingRequestsAlert(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    if (!_initialSnapshotHandled) {
      _initialSnapshotHandled = true;
      for (final doc in snapshot.docs) {
        _seenRequestIds.add(doc.id);
      }
      return;
    }

    for (final change in snapshot.docChanges) {
      if (change.type != DocumentChangeType.added) continue;
      final doc = change.doc;
      if (_seenRequestIds.contains(doc.id)) continue;
      _seenRequestIds.add(doc.id);

      final data = doc.data();
      if (data == null) continue;
      final patientName =
          data['patientName']?.toString() ?? AppLocale.text('مريض', 'Patient');
      final patientLoc = data['patientLocation'] as GeoPoint?;
      String distanceText = '';
      if (patientLoc != null && widget.profile.location != null) {
        final km = LocationHelper.distanceInKm(
          widget.profile.location!,
          patientLoc,
        );
        final formatted = LocationHelper.formatDistance(km);
        distanceText = AppLocale.text(
          ' (يبعد $formatted)',
          ' ($formatted away)',
        );
      }

      ref
          .read(notificationServiceProvider)
          .showLocalAlert(
            title: AppLocale.text(
              'روشتة جديدة عاجلة وصلت!',
              'New urgent prescription received!',
            ),
            body: AppLocale.text(
              'مريض: $patientName$distanceText - افتح التطبيق للرد بتوفر الدواء',
              'Patient: $patientName$distanceText - Open app to confirm availability',
            ),
            payloadData: {'type': 'new_request', 'requestId': doc.id},
          );

      if (!mounted) continue;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocale.text(
              'وصلت روشتة جديدة من $patientName$distanceText',
              'New prescription from $patientName$distanceText',
            ),
            textDirection: AppLocale.direction,
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    _alertSubscription?.cancel();
    super.dispose();
  }

  Future<void> _logout() async {
    await ref.read(appRepositoryProvider).signOut();
  }

  Future<void> _openImage(String requestId, String base64) async {
    final bytes = _getDecodedImage(requestId, base64);
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: AppLocale.text('عرض الروشتة', 'View prescription'),
      pageBuilder: (dialogContext, _, _) {
        return Scaffold(
          backgroundColor: Colors.black.withValues(alpha: 0.94),
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            title: Text(
              AppLocale.text('تكبير صورة الروشتة', 'Zoom prescription image'),
            ),
          ),
          body: InteractiveViewer(
            minScale: 0.8,
            maxScale: 6,
            child: Center(
              child: bytes == null
                  ? Text(
                      AppLocale.text(
                        'تعذر عرض بيانات صورة الروشتة',
                        'Could not display prescription image',
                      ),
                      style: const TextStyle(color: AppColors.textSecondary),
                    )
                  : Image.memory(bytes, fit: BoxFit.contain),
            ),
          ),
        );
      },
    );
  }

  Uint8List? _getDecodedImage(String requestId, String base64) {
    if (_decodedImages.containsKey(requestId)) {
      return _decodedImages[requestId];
    }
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

  Future<void> _acceptRequest(String requestId) async {
    try {
      await ref
          .read(appRepositoryProvider)
          .acceptRequest(requestId: requestId, pharmacy: widget.profile);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocale.text(
              'تم قبول الطلب بنجاح وإشعار المريض',
              'Request accepted and patient notified',
            ),
            textDirection: AppLocale.direction,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.toString().replaceFirst('Exception: ', ''),
            textDirection: AppLocale.direction,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final pharmacyLoc = widget.profile.location;

    return GlassScaffold(
      appBar: AppBar(
        title: Text(
          widget.profile.pharmacyName ??
              AppLocale.text('لوحة الصيدلية', 'Pharmacy dashboard'),
        ),
        leading: IconButton(
          onPressed: () =>
              showEditProfileSheet(context: context, profile: widget.profile),
          tooltip: AppLocale.text(
            'تعديل بيانات وموقع الصيدلية',
            'Edit pharmacy info and location',
          ),
          icon: const Icon(Icons.edit_location_alt_outlined),
        ),
        actions: [
         
          IconButton(
            onPressed: _logout,
            tooltip: AppLocale.signOut,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
            child: GlassContainer(
              padding: const EdgeInsets.all(14),
              borderRadius: 20,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.storefront_rounded,
                        color: AppColors.softMint,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          pharmacyLoc == null
                              ? AppLocale.text(
                                  'موقع الصيدلية غير محدد!',
                                  'Pharmacy location is not set!',
                                )
                              : (widget.profile.locationLabel?.isNotEmpty ==
                                        true
                                    ? widget.profile.locationLabel!
                                    : LocationHelper.formatCoords(pharmacyLoc)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: pharmacyLoc == null
                                ? AppColors.dangerRose
                                : AppColors.textSecondary,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => showEditProfileSheet(
                          context: context,
                          profile: widget.profile,
                        ),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryEmerald.withValues(
                              alpha: 0.18,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            AppLocale.text('تعديل الموقع', 'Edit location'),
                            style: const TextStyle(
                              color: AppColors.softMint,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ChoiceChip(
                          label: Text(
                            AppLocale.text(
                              'الأقرب لموقعي (الأولوية)',
                              'Nearest to me (Priority)',
                            ),
                          ),
                          selected: _sortMode == 'nearest',
                          onSelected: (_) =>
                              setState(() => _sortMode = 'nearest'),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: Text(
                            AppLocale.text(
                              'قريبة جداً (أقل من 5 كم)',
                              'Very close (< 5 km)',
                            ),
                          ),
                          selected: _sortMode == 'nearby_only',
                          onSelected: (_) =>
                              setState(() => _sortMode = 'nearby_only'),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: Text(
                            AppLocale.text('الأحدث وصولاً', 'Newest first'),
                          ),
                          selected: _sortMode == 'newest',
                          onSelected: (_) =>
                              setState(() => _sortMode = 'newest'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _requestsStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: AppColors.primaryEmerald,
                    ),
                  );
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      AppLocale.text(
                        'تعذر تحميل الطلبات حالياً',
                        'Could not load requests right now',
                      ),
                      style: const TextStyle(color: AppColors.textPrimary),
                    ),
                  );
                }

                final rawDocs = snapshot.data?.docs ?? [];
                final enriched = rawDocs.map((doc) {
                  final data = doc.data();
                  final patientLoc = data['patientLocation'] as GeoPoint?;
                  double? distanceKm;
                  if (patientLoc != null && pharmacyLoc != null) {
                    distanceKm = LocationHelper.distanceInKm(
                      pharmacyLoc,
                      patientLoc,
                    );
                  }
                  return _RequestItem(
                    doc: doc,
                    data: data,
                    distanceKm: distanceKm,
                  );
                }).toList();

                var visible = enriched;
                if (_sortMode == 'nearby_only') {
                  visible = enriched
                      .where(
                        (item) =>
                            item.distanceKm != null && item.distanceKm! <= 5.0,
                      )
                      .toList();
                }

                if (_sortMode == 'nearest' || _sortMode == 'nearby_only') {
                  visible.sort((a, b) {
                    final da = a.distanceKm ?? double.infinity;
                    final db = b.distanceKm ?? double.infinity;
                    return da.compareTo(db);
                  });
                }

                if (visible.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: GlassContainer(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.notifications_paused_rounded,
                              size: 54,
                              color: AppColors.textMuted,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _sortMode == 'nearby_only'
                                  ? AppLocale.text(
                                      'لا توجد روشتات في نطاق 5 كم حالياً',
                                      'No prescriptions within 5 km right now',
                                    )
                                  : AppLocale.text(
                                      'لا توجد روشتات نشطة حالياً، سيصلك إشعار فوري عند إرسال أي روشتة',
                                      'No active prescriptions right now. You will get an instant notification when a new request arrives.',
                                    ),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                  itemCount: visible.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final item = visible[index];
                    final doc = item.doc;
                    final data = item.data;
                    final dist = item.distanceKm;
                    final isVeryClose = dist != null && dist <= 2.0;
                    final createdAt = data['createdAt'] is Timestamp
                        ? data['createdAt'] as Timestamp
                        : null;
                    final patientLocationLabel =
                        data['patientLocationLabel']?.toString() ?? '';

                    return StreamBuilder<
                      DocumentSnapshot<Map<String, dynamic>>
                    >(
                      stream: doc.reference
                          .collection('responses')
                          .doc(widget.profile.uid)
                          .snapshots(),
                      builder: (context, responseSnapshot) {
                        final responded = responseSnapshot.data?.exists == true;

                        return GlassContainer(
                          padding: const EdgeInsets.all(16),
                          borderColor: isVeryClose && !responded
                              ? AppColors.primaryEmerald.withValues(alpha: 0.45)
                              : null,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(9),
                                    decoration: BoxDecoration(
                                      color: AppColors.primaryEmerald
                                          .withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Icon(
                                      Icons.medication_liquid_rounded,
                                      color: AppColors.softMint,
                                      size: 21,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          data['patientName']?.toString() ??
                                              AppLocale.text('مريض', 'Patient'),
                                          style: const TextStyle(
                                            color: AppColors.textPrimary,
                                            fontSize: 17,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                        Text(
                                          LocationHelper.formatTimeAgo(
                                            createdAt,
                                          ),
                                          style: const TextStyle(
                                            color: AppColors.textMuted,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (dist != null)
                                    StatusBadge(
                                      label:
                                          '${LocationHelper.formatDistance(dist)} • ${LocationHelper.priorityTierLabel(dist)}',
                                      color: isVeryClose
                                          ? AppColors.primaryEmerald
                                          : AppColors.clinicalBlue,
                                      icon: Icons.near_me_rounded,
                                    ),
                                ],
                              ),
                              if (patientLocationLabel.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.place_outlined,
                                      size: 16,
                                      color: AppColors.textMuted,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        patientLocationLabel,
                                        style: const TextStyle(
                                          color: AppColors.textSecondary,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              if ((data['note']?.toString() ?? '')
                                  .isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.05),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    AppLocale.text(
                                      'ملاحظة المريض: ${data['note']}',
                                      'Patient note: ${data['note']}',
                                    ),
                                    style: const TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 12),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: AspectRatio(
                                  aspectRatio: 1.55,
                                  child: InkWell(
                                    onTap: () => _openImage(
                                      doc.id,
                                      data['imageBase64']?.toString() ?? '',
                                    ),
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        Builder(
                                          builder: (context) {
                                            final bytes = _getDecodedImage(
                                              doc.id,
                                              data['imageBase64']?.toString() ??
                                                  '',
                                            );
                                            if (bytes == null) {
                                              return Center(
                                                child: Text(
                                                  AppLocale.text(
                                                    'تعذر عرض صورة الروشتة',
                                                    'Could not display prescription image',
                                                  ),
                                                  style: const TextStyle(
                                                    color: AppColors.textMuted,
                                                  ),
                                                ),
                                              );
                                            }
                                            return Image.memory(
                                              bytes,
                                              fit: BoxFit.cover,
                                            );
                                          },
                                        ),
                                        Positioned(
                                          bottom: 8,
                                          left: 8,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.black.withValues(
                                                alpha: 0.65,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                  Icons.zoom_in_rounded,
                                                  color: Colors.white,
                                                  size: 16,
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  AppLocale.text(
                                                    'اضغط للتكبير',
                                                    'Tap to zoom',
                                                  ),
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              if (responded)
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryEmerald.withValues(
                                      alpha: 0.16,
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: AppColors.primaryEmerald
                                          .withValues(alpha: 0.42),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(
                                        Icons.check_circle_rounded,
                                        color: AppColors.softMint,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        AppLocale.text(
                                          'تم إرسال ردك وإخطار المريض',
                                          'Your reply was sent and patient notified',
                                        ),
                                        style: const TextStyle(
                                          color: AppColors.softMint,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              else
                                GlassButton(
                                  label: AppLocale.text(
                                    'متوفر عندي',
                                    'Available here',
                                  ),
                                  icon: Icons.done_all_rounded,
                                  height: 52,
                                  onPressed: () => _acceptRequest(doc.id),
                                ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _RequestItem {
  const _RequestItem({
    required this.doc,
    required this.data,
    required this.distanceKm,
  });

  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  final Map<String, dynamic> data;
  final double? distanceKm;
}
