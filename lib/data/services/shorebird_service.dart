import 'package:flutter/foundation.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';

class ShorebirdStatusInfo {
  const ShorebirdStatusInfo({
    required this.isAvailable,
    this.currentPatchNumber,
    this.updateReady = false,
    this.isChecking = false,
  });

  final bool isAvailable;
  final int? currentPatchNumber;
  final bool updateReady;
  final bool isChecking;
}

class ShorebirdService {
  ShorebirdService() : _updater = ShorebirdUpdater();

  final ShorebirdUpdater _updater;
  final ValueNotifier<ShorebirdStatusInfo> statusNotifier = ValueNotifier(
    const ShorebirdStatusInfo(isAvailable: false),
  );

  Future<void> initializeAndCheck() async {
    try {
      if (!_updater.isAvailable) {
        statusNotifier.value = const ShorebirdStatusInfo(isAvailable: false);
        return;
      }

      statusNotifier.value = const ShorebirdStatusInfo(
        isAvailable: true,
        isChecking: true,
      );

      final currentPatch = await _updater.readCurrentPatch();
      final updateStatus = await _updater.checkForUpdate();

      if (updateStatus == UpdateStatus.outdated) {
        await _updater.update();
        statusNotifier.value = ShorebirdStatusInfo(
          isAvailable: true,
          currentPatchNumber: currentPatch?.number,
          updateReady: true,
          isChecking: false,
        );
      } else {
        statusNotifier.value = ShorebirdStatusInfo(
          isAvailable: true,
          currentPatchNumber: currentPatch?.number,
          updateReady: updateStatus == UpdateStatus.restartRequired,
          isChecking: false,
        );
      }
    } catch (e) {
      debugPrint('Shorebird check skipped: $e');
      statusNotifier.value = const ShorebirdStatusInfo(isAvailable: false);
    }
  }

  Future<String> manualCheckForUpdate() async {
    try {
      if (!_updater.isAvailable) {
        return 'التحديثات الفورية تعمل في نسخة الإصدار الرسمي المثبتة';
      }
      statusNotifier.value = ShorebirdStatusInfo(
        isAvailable: true,
        currentPatchNumber: statusNotifier.value.currentPatchNumber,
        updateReady: statusNotifier.value.updateReady,
        isChecking: true,
      );

      final currentPatch = await _updater.readCurrentPatch();
      final status = await _updater.checkForUpdate();

      if (status == UpdateStatus.outdated) {
        await _updater.update();
        statusNotifier.value = ShorebirdStatusInfo(
          isAvailable: true,
          currentPatchNumber: currentPatch?.number,
          updateReady: true,
          isChecking: false,
        );
        return 'تم تحميل تحديث جديد بنجاح، أعد تشغيل التطبيق لتفعيله';
      } else if (status == UpdateStatus.restartRequired) {
        statusNotifier.value = ShorebirdStatusInfo(
          isAvailable: true,
          currentPatchNumber: currentPatch?.number,
          updateReady: true,
          isChecking: false,
        );
        return 'يوجد تحديث جاهز، أعد فتح التطبيق لتفعيله فوراً';
      }

      statusNotifier.value = ShorebirdStatusInfo(
        isAvailable: true,
        currentPatchNumber: currentPatch?.number,
        updateReady: false,
        isChecking: false,
      );
      return 'التطبيق محدث لأحدث إصدار متاح';
    } catch (_) {
      statusNotifier.value = ShorebirdStatusInfo(
        isAvailable: statusNotifier.value.isAvailable,
        currentPatchNumber: statusNotifier.value.currentPatchNumber,
        updateReady: statusNotifier.value.updateReady,
        isChecking: false,
      );
      return 'تعذر التحقق من التحديثات حالياً';
    }
  }
}
