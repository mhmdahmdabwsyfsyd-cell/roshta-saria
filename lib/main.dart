import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/localization/app_locale.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/app_repository.dart';
import 'data/services/google_play_update_service.dart';
import 'data/services/notification_service.dart';
import 'data/services/shorebird_service.dart';
import 'domain/entities/user_profile.dart';
import 'firebase_options.dart';
import 'presentation/screens/magic_splash_screen.dart';
import 'presentation/screens/patient_screen.dart';
import 'presentation/screens/pharmacy_screen.dart';
import 'presentation/screens/request_details_screen.dart';
import 'presentation/screens/role_screen.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

final appRepositoryProvider = Provider<AppRepository>((ref) => AppRepository());

class ActiveProfileNotifier extends Notifier<UserProfile?> {
  @override
  UserProfile? build() => null;

  void updateProfile(UserProfile? profile) {
    state = profile;
  }
}

final activeProfileProvider =
    NotifierProvider<ActiveProfileNotifier, UserProfile?>(
      ActiveProfileNotifier.new,
    );

final notificationServiceProvider = Provider<NotificationService>(
  (ref) => NotificationService(),
);
final shorebirdServiceProvider = Provider<ShorebirdService>(
  (ref) => ShorebirdService(),
);
final googlePlayUpdateServiceProvider = Provider<GooglePlayUpdateService>(
  (ref) => GooglePlayUpdateService(),
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppLocale.init();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  if (FirebaseAuth.instance.currentUser == null) {
    try {
      await FirebaseAuth.instance.signInAnonymously();
    } catch (e) {
      debugPrint('Initial anonymous auth deferred: $e');
    }
  }

  final notificationService = NotificationService();
  await notificationService.initNotifications();

  final shorebirdService = ShorebirdService();
  shorebirdService.initializeAndCheck();

  final googlePlayUpdateService = GooglePlayUpdateService();
  googlePlayUpdateService.initializeAndCheck();

  runApp(
    ProviderScope(
      overrides: [
        notificationServiceProvider.overrideWithValue(notificationService),
        shorebirdServiceProvider.overrideWithValue(shorebirdService),
        googlePlayUpdateServiceProvider.overrideWithValue(
          googlePlayUpdateService,
        ),
      ],
      child: const RoshtaApp(),
    ),
  );
}

class RoshtaApp extends ConsumerStatefulWidget {
  const RoshtaApp({super.key});

  @override
  ConsumerState<RoshtaApp> createState() => _RoshtaAppState();
}

class _RoshtaAppState extends ConsumerState<RoshtaApp> {
  late final Stream<User?> _authStream;
  String? _cachedUid;
  Stream<UserProfile?>? _profileStream;
  UserProfile? _activeProfile;
  bool _signingInAnonymously = false;
  String? _authInitError;

  @override
  void initState() {
    super.initState();
    _authStream = FirebaseAuth.instance.authStateChanges();

    NotificationService.onNotificationTap = (payload) {
      final requestId = payload['requestId']?.toString();
      final profile = _activeProfile;
      if (requestId == null || requestId.isEmpty || profile == null) return;

      if (profile.isPatient) {
        rootNavigatorKey.currentState?.push(
          MaterialPageRoute(
            builder: (_) => RequestDetailsScreen(
              requestId: requestId,
              patientProfile: profile,
            ),
          ),
        );
      }
    };
  }

  Future<void> _ensureAnonymousSession() async {
    if (_signingInAnonymously || FirebaseAuth.instance.currentUser != null) {
      return;
    }
    _signingInAnonymously = true;
    try {
      await FirebaseAuth.instance.signInAnonymously();
      if (mounted && _authInitError != null) {
        setState(() => _authInitError = null);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _authInitError =
              'تعذر الاتصال بالخادم، تأكد من الإنترنت وحاول مجدداً';
        });
      }
    } finally {
      _signingInAnonymously = false;
    }
  }

  Stream<UserProfile?> _getProfileStream(String uid) {
    if (_cachedUid == uid && _profileStream != null) {
      return _profileStream!;
    }
    _cachedUid = uid;
    _profileStream = ref.read(appRepositoryProvider).watchProfile(uid);
    return _profileStream!;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: rootNavigatorKey,
      debugShowCheckedModeBanner: false,
      title: AppLocale.appName,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        final updateService = ref.read(googlePlayUpdateServiceProvider);
        return Directionality(
          textDirection: TextDirection.rtl,
          child: ValueListenableBuilder<GooglePlayUpdateStatus>(
            valueListenable: updateService.statusNotifier,
            builder: (context, updateStatus, child) {
              if (updateStatus.state != GooglePlayUpdateState.readyToInstall) {
                return child!;
              }
              return Stack(
                children: [
                  child!,
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 16,
                    child: SafeArea(
                      child: Material(
                        color: AppColors.primaryEmerald,
                        borderRadius: BorderRadius.circular(18),
                        elevation: 8,
                        child: ListTile(
                          leading: const Icon(
                            Icons.system_update_rounded,
                            color: Colors.white,
                          ),
                          title: const Text(
                            'تحديث Google Play جاهز للتثبيت',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          trailing: TextButton(
                            onPressed: updateService.completeUpdate,
                            child: const Text(
                              'إعادة التشغيل',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
            child: child,
          ),
        );
      },
      theme: AppTheme.darkTheme,
      home: MagicSplashScreen(
        nextScreen: StreamBuilder<User?>(
          stream: _authStream,
          builder: (context, authSnapshot) {
            final user = authSnapshot.data;
            if (authSnapshot.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(
                  child: CircularProgressIndicator(
                    color: AppColors.primaryEmerald,
                  ),
                ),
              );
            }
            if (user == null) {
              _cachedUid = null;
              _profileStream = null;
              _activeProfile = null;
              if (_authInitError != null) {
                return Scaffold(
                  body: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _authInitError!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: () {
                              setState(() => _authInitError = null);
                              _ensureAnonymousSession();
                            },
                            child: const Text('إعادة المحاولة'),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }
              Future.microtask(_ensureAnonymousSession);
              return const Scaffold(
                body: Center(
                  child: CircularProgressIndicator(
                    color: AppColors.primaryEmerald,
                  ),
                ),
              );
            }
            return StreamBuilder<UserProfile?>(
              stream: _getProfileStream(user.uid),
              builder: (context, profileSnapshot) {
                if (profileSnapshot.connectionState ==
                    ConnectionState.waiting) {
                  return const Scaffold(
                    body: Center(
                      child: CircularProgressIndicator(
                        color: AppColors.primaryEmerald,
                      ),
                    ),
                  );
                }
                if (profileSnapshot.hasError) {
                  return Scaffold(
                    body: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'تعذر تحميل بيانات الحساب، تحقق من الاتصال وحاول مجدداً',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              onPressed: () => setState(() {
                                _cachedUid = null;
                                _profileStream = null;
                              }),
                              child: const Text('إعادة المحاولة'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                final profile = profileSnapshot.data;
                _activeProfile = profile;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  ref
                      .read(activeProfileProvider.notifier)
                      .updateProfile(profile);
                });
                if (profile == null) {
                  return const RoleScreen();
                }
                if (profile.isPharmacy) {
                  return PharmacyScreen(profile: profile);
                }
                return PatientScreen(profile: profile);
              },
            );
          },
        ),
      ),
    );
  }
}
