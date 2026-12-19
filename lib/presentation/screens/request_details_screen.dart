import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/localization/app_locale.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/image_helper.dart';
import '../../core/utils/location_helper.dart';
import '../../domain/entities/user_profile.dart';
import '../../main.dart';
import '../widgets/glass_widgets.dart';

class RequestDetailsScreen extends ConsumerStatefulWidget {
  const RequestDetailsScreen({
    super.key,
    required this.requestId,
    required this.patientProfile,
  });

  final String requestId;
  final UserProfile patientProfile;

  @override
  ConsumerState<RequestDetailsScreen> createState() =>
      _RequestDetailsScreenState();
}

class _RequestDetailsScreenState extends ConsumerState<RequestDetailsScreen> {
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _requestStream;

  @override
  void initState() {
    super.initState();
    _requestStream = ref
        .read(appRepositoryProvider)
        .requestStream(widget.requestId);
  }

  Future<void> _openMaps(GeoPoint location) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${location.latitude},${location.longitude}&travelmode=driving',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _cancel() async {
    await ref.read(appRepositoryProvider).cancelRequest(widget.requestId);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _close() async {
    await ref.read(appRepositoryProvider).closeRequest(widget.requestId);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      appBar: AppBar(title: const Text('متابعة الروشتة')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _requestStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.primaryEmerald),
            );
          }
          if (snapshot.hasError ||
              !snapshot.hasData ||
              !snapshot.data!.exists) {
            return const Center(
              child: Text(
                'تعذر تحميل تفاصيل الطلب',
                textDirection: TextDirection.rtl,
              ),
            );
          }

          final data = snapshot.data!.data()!;
          final status = data['status']?.toString() ?? 'pending';
          final note = data['note']?.toString() ?? '';
          final imageBase64 = data['imageBase64']?.toString() ?? '';
          final pharmacyName = data['acceptedPharmacyName']?.toString() ?? '';
          final acceptedLocation = data['acceptedPharmacyLocation'] is GeoPoint
              ? data['acceptedPharmacyLocation'] as GeoPoint
              : null;
          final patientLocation = data['patientLocation'] is GeoPoint
              ? data['patientLocation'] as GeoPoint
              : widget.patientProfile.location;

          Widget imageWidget = const Icon(
            Icons.receipt_long_rounded,
            color: AppColors.softMint,
            size: 48,
          );
          if (imageBase64.isNotEmpty) {
            try {
              imageWidget = Image.memory(
                ImageHelper.decodeSafely(imageBase64),
                fit: BoxFit.cover,
              );
            } catch (_) {}
          }

          final distance = acceptedLocation != null && patientLocation != null
              ? LocationHelper.distanceInKm(patientLocation, acceptedLocation)
              : null;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              GlassContainer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: AspectRatio(aspectRatio: 1.5, child: imageWidget),
                    ),
                    const SizedBox(height: 14),
                    if (note.isNotEmpty)
                      Text(
                        note,
                        textAlign: AppLocale.startAlign,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    const SizedBox(height: 10),
                    StatusBadge(
                      label: status == 'accepted'
                          ? 'تم قبول طلبك من صيدلية'
                          : status == 'cancelled'
                          ? 'تم إلغاء الطلب'
                          : 'جاري البحث في الصيدليات القريبة',
                      color: status == 'accepted'
                          ? AppColors.primaryEmerald
                          : AppColors.clinicalBlue,
                      icon: status == 'accepted'
                          ? Icons.check_circle_rounded
                          : Icons.radar_rounded,
                    ),
                  ],
                ),
              ),
              if (status == 'accepted') ...[
                const SizedBox(height: 16),
                GlassContainer(
                  borderColor: AppColors.primaryEmerald.withValues(alpha: 0.5),
                  tintColor: AppColors.primaryEmerald,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'تم العثور على الدواء',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.softMint,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        pharmacyName.isNotEmpty
                            ? pharmacyName
                            : 'الصيدلية المقبولة',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (distance != null)
                        Text(
                          LocationHelper.formatDistance(distance),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      const SizedBox(height: 12),
                      GlassButton(
                        label: 'افتح الطريق في خرائط Google',
                        icon: Icons.directions_rounded,
                        onPressed: acceptedLocation == null
                            ? null
                            : () => _openMaps(acceptedLocation),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              if (status == 'pending' || status == 'accepted')
                GlassButton(
                  label: 'إلغاء الطلب',
                  icon: Icons.cancel_outlined,
                  color: AppColors.dangerRose,
                  onPressed: _cancel,
                ),
              const SizedBox(height: 10),
              if (status != 'cancelled')
                GlassButton(
                  label: 'تم الحصول على الدواء / إغلاق الطلب',
                  icon: Icons.verified_rounded,
                  color: AppColors.warningAmber,
                  onPressed: _close,
                ),
            ],
          );
        },
      ),
    );
  }
}
