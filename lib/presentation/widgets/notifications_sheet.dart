import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_locale.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/location_helper.dart';
import '../../domain/entities/app_notification.dart';
import '../../domain/entities/user_profile.dart';
import '../../main.dart';
import '../screens/request_details_screen.dart';
import 'glass_widgets.dart';

Future<void> showNotificationsSheet({
  required BuildContext context,
  required UserProfile profile,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _NotificationsSheet(profile: profile),
  );
}

class _NotificationsSheet extends ConsumerWidget {
  const _NotificationsSheet({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(appRepositoryProvider);

    return DraggableScrollableSheet(
      initialChildSize: 0.68,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: AppColors.cardSurface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
          ),
          child: Column(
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
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                child: Row(
                  children: [
                    const Icon(
                      Icons.notifications_active_rounded,
                      color: AppColors.primaryEmerald,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        AppLocale.text(
                          'الإشعارات والرسائل',
                          'Notifications and messages',
                        ),
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          repo.markAllNotificationsRead(profile.uid),
                      child: Text(
                        AppLocale.text(
                          'تحديد الكل كمقروء',
                          'Mark all as read',
                        ),
                        style: const TextStyle(
                          color: AppColors.clinicalBlue,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(color: Colors.white12, height: 1),
              Expanded(
                child: StreamBuilder<List<AppNotification>>(
                  stream: repo.watchUserNotifications(profile.uid),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(
                        child: CircularProgressIndicator(
                          color: AppColors.primaryEmerald,
                        ),
                      );
                    }
                    final items = snapshot.data ?? [];
                    if (items.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.mark_email_read_outlined,
                                size: 52,
                                color: AppColors.textMuted,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                AppLocale.text(
                                  'لا توجد إشعارات أو رسائل جديدة حالياً',
                                  'No new notifications or messages right now',
                                ),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    return ListView.separated(
                      controller: scrollController,
                      padding: const EdgeInsets.all(16),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final notif = items[index];
                        final isFull = notif.availability == 'full';
                        return GlassContainer(
                          padding: const EdgeInsets.all(14),
                          borderRadius: 18,
                          tintColor: notif.isRead
                              ? Colors.white
                              : AppColors.primaryEmerald,
                          borderColor: notif.isRead
                              ? Colors.white.withValues(alpha: 0.14)
                              : AppColors.primaryEmerald.withValues(alpha: 0.50),
                          onTap: () async {
                            if (!notif.isRead) {
                              await repo.markNotificationRead(
                                profile.uid,
                                notif.id,
                              );
                            }
                            if (!context.mounted) return;
                            final reqId = notif.requestId;
                            if (reqId != null &&
                                reqId.isNotEmpty &&
                                profile.isPatient) {
                              Navigator.of(context).pop();
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => RequestDetailsScreen(
                                    requestId: reqId,
                                    patientProfile: profile,
                                  ),
                                ),
                              );
                            }
                          },
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color:
                                      (isFull
                                              ? AppColors.primaryEmerald
                                              : AppColors.warningAmber)
                                          .withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Icon(
                                  isFull
                                      ? Icons.check_circle_rounded
                                      : Icons.medication_rounded,
                                  color: isFull
                                      ? AppColors.softMint
                                      : AppColors.softAmber,
                                  size: 22,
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
                                            notif.title,
                                            style: const TextStyle(
                                              color: AppColors.textPrimary,
                                              fontWeight: FontWeight.w800,
                                              fontSize: 14.5,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          LocationHelper.formatTimeAgo(
                                            notif.createdAt,
                                          ),
                                          style: const TextStyle(
                                            color: AppColors.textMuted,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      notif.body,
                                      style: const TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 13.5,
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}