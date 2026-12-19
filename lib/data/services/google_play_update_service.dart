import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_update/in_app_update.dart';

enum GooglePlayUpdateState {
  unavailable,
  checking,
  updateAvailable,
  downloading,
  readyToInstall,
  failed,
}

class GooglePlayUpdateStatus {
  const GooglePlayUpdateStatus({
    required this.state,
    this.availableVersionCode,
  });

  final GooglePlayUpdateState state;
  final int? availableVersionCode;
}

class GooglePlayUpdateService {
  final ValueNotifier<GooglePlayUpdateStatus> statusNotifier = ValueNotifier(
    const GooglePlayUpdateStatus(state: GooglePlayUpdateState.unavailable),
  );

  StreamSubscription<InstallStatus>? _installSubscription;

  Future<void> initializeAndCheck() async {
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android)) {
      statusNotifier.value = const GooglePlayUpdateStatus(
        state: GooglePlayUpdateState.unavailable,
      );
      return;
    }

    statusNotifier.value = const GooglePlayUpdateStatus(
      state: GooglePlayUpdateState.checking,
    );

    try {
      final updateInfo = await InAppUpdate.checkForUpdate();
      if (updateInfo.updateAvailability != UpdateAvailability.updateAvailable) {
        statusNotifier.value = const GooglePlayUpdateStatus(
          state: GooglePlayUpdateState.unavailable,
        );
        return;
      }

      statusNotifier.value = GooglePlayUpdateStatus(
        state: GooglePlayUpdateState.updateAvailable,
        availableVersionCode: updateInfo.availableVersionCode,
      );

      if (updateInfo.immediateUpdateAllowed && updateInfo.updatePriority >= 4) {
        await InAppUpdate.performImmediateUpdate();
        return;
      }

      await _listenForInstallStatus();
      await InAppUpdate.startFlexibleUpdate();
    } catch (error) {
      statusNotifier.value = const GooglePlayUpdateStatus(
        state: GooglePlayUpdateState.failed,
      );
      debugPrint('Google Play in-app update check failed: $error');
    }
  }

  Future<void> _listenForInstallStatus() async {
    await _installSubscription?.cancel();
    _installSubscription = InAppUpdate.installUpdateListener.listen((status) {
      switch (status) {
        case InstallStatus.pending:
        case InstallStatus.downloading:
          statusNotifier.value = GooglePlayUpdateStatus(
            state: GooglePlayUpdateState.downloading,
            availableVersionCode: statusNotifier.value.availableVersionCode,
          );
          break;
        case InstallStatus.downloaded:
          statusNotifier.value = GooglePlayUpdateStatus(
            state: GooglePlayUpdateState.readyToInstall,
            availableVersionCode: statusNotifier.value.availableVersionCode,
          );
          break;
        case InstallStatus.failed:
        case InstallStatus.canceled:
          statusNotifier.value = const GooglePlayUpdateStatus(
            state: GooglePlayUpdateState.failed,
          );
          break;
        default:
          break;
      }
    });
  }

  Future<void> completeUpdate() async {
    await InAppUpdate.completeFlexibleUpdate();
  }

  void dispose() {
    _installSubscription?.cancel();
  }
}
