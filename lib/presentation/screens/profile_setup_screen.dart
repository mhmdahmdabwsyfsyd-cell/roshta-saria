import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/localization/app_locale.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/location_helper.dart';
import '../../domain/entities/user_profile.dart';
import '../../main.dart';
import '../widgets/glass_widgets.dart';
import '../widgets/location_picker_sheet.dart';
import 'patient_screen.dart';
import 'pharmacy_screen.dart';

class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key, this.initialRole = 'patient'});

  final String initialRole;

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _pharmacyController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  String _role = 'patient';
  String _contactType = 'both';
  GeoPoint? _location;
  String? _locationLabel;
  bool _loading = false;
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    _role = widget.initialRole;
    final currentEmail = FirebaseAuth.instance.currentUser?.email;
    if (currentEmail != null && currentEmail.isNotEmpty) {
      _emailController.text = currentEmail;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _pharmacyController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message, textDirection: TextDirection.rtl)),
    );
  }

  Future<void> _openLocationPicker() async {
    final result = await showLocationPickerSheet(
      context: context,
      initialLocation: _location,
      initialLabel: _locationLabel,
      title: _role == 'pharmacy'
          ? 'تحديد موقع الصيدلية'
          : 'تحديد موقعك (اختياري)',
    );
    if (result != null && mounted) {
      setState(() {
        _location = result.location;
        _locationLabel = result.locationLabel;
      });
      _message('تم اعتماد الموقع بنجاح');
    }
  }

  Future<void> _save() async {
    if (_loading) return;
    if (!_formKey.currentState!.validate()) return;
    if (_role == 'pharmacy' &&
        (_location == null || _phoneController.text.trim().isEmpty)) {
      _message('يرجى تحديد موقع الصيدلية ورقم التواصل لإتمام التسجيل');
      return;
    }

    final optionalEmail = _emailController.text.trim();
    final optionalPassword = _passwordController.text;

    if (optionalEmail.isNotEmpty && optionalPassword.length < 6) {
      _message(
        'إذا أدخلت بريداً إلكترونياً، اكتب كلمة مرور من 6 أحرف على الأقل',
      );
      return;
    }
    if (optionalPassword.isNotEmpty && optionalEmail.isEmpty) {
      _message('إذا كتبت كلمة مرور، أدخل البريد الإلكتروني (Gmail) أولاً');
      return;
    }

    setState(() => _loading = true);
    try {
      var user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        final cred = await FirebaseAuth.instance.signInAnonymously().timeout(
          const Duration(seconds: 12),
        );
        user = cred.user;
      }
      final resolvedUser = user;
      if (resolvedUser == null) {
        throw Exception('تعذر إنشاء جلسة المستخدم');
      }

      if (optionalEmail.isNotEmpty &&
          optionalPassword.isNotEmpty &&
          resolvedUser.isAnonymous) {
        try {
          final emailCredential = EmailAuthProvider.credential(
            email: optionalEmail,
            password: optionalPassword,
          );
          final linked = await resolvedUser
              .linkWithCredential(emailCredential)
              .timeout(const Duration(seconds: 12));
          user = linked.user ?? resolvedUser;
        } on FirebaseAuthException catch (e) {
          if (e.code == 'email-already-in-use' ||
              e.code == 'credential-already-in-use') {
            _message('هذا البريد مسجل بحساب سابق، استخدم زر استرجاع الحساب');
            return;
          }
        } catch (_) {
          // Keep the anonymous session; linking is optional.
        }
      }

      final finalUser = user ?? resolvedUser;
      final uid = finalUser.uid;
      final profile = UserProfile(
        uid: uid,
        fullName: _nameController.text.trim(),
        role: _role,
        pharmacyName: _role == 'pharmacy'
            ? _pharmacyController.text.trim()
            : null,
        location: _location,
        locationLabel: _locationLabel,
        phone: _phoneController.text.trim().isEmpty
            ? null
            : _phoneController.text.trim(),
        contactType: _role == 'pharmacy' ? _contactType : null,
      );

      await ref.read(appRepositoryProvider).saveProfile(profile);

      ref.read(activeProfileProvider.notifier).updateProfile(profile);

      Future(() async {
        try {
          final preferences = await SharedPreferences.getInstance();
          await preferences.setString('selected_role', _role);
          if (_role == 'pharmacy') {
            await preferences.setString(
              'pharmacy_name',
              _pharmacyController.text.trim(),
            );
            await preferences.setString(
              'pharmacy_phone',
              _phoneController.text.trim(),
            );
          }
        } catch (_) {}

        try {
          await ref
              .read(notificationServiceProvider)
              .saveTokenAndListen(uid, role: _role);
          if (_role == 'pharmacy') {
            await ref.read(notificationServiceProvider).subscribePharmacy();
          }
        } catch (_) {}
      });

      if (!mounted) return;
      rootNavigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => _role == 'pharmacy'
              ? PharmacyScreen(profile: profile)
              : PatientScreen(profile: profile),
        ),
        (route) => false,
      );
    } catch (error) {
      debugPrint('Profile setup save failed: $error');
      if (mounted) {
        _message('تعذر حفظ البيانات، يرجى المحاولة مرة أخرى');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isPharmacy = _role == 'pharmacy';

    return GlassScaffold(
      appBar: AppBar(title: Text(AppLocale.setupAccount)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: GlassContainer(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'اختر نوع الحساب',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _RoleSelectorCard(
                            title: AppLocale.patient,
                            subtitle: 'إرسال الروشتات والبحث عن دواء',
                            icon: Icons.person_search_rounded,
                            selected: !isPharmacy,
                            accent: AppColors.clinicalBlue,
                            onTap: () => setState(() => _role = 'patient'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _RoleSelectorCard(
                            title: AppLocale.pharmacy,
                            subtitle: 'استقبال الروشتات والرد بتوفرها',
                            icon: Icons.local_pharmacy_rounded,
                            selected: isPharmacy,
                            accent: AppColors.primaryEmerald,
                            onTap: () => setState(() => _role = 'pharmacy'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    GlassTextField(
                      controller: _nameController,
                      label: isPharmacy
                          ? 'اسم المسؤول / الصيدلي'
                          : 'الاسم الكامل',
                      icon: Icons.person_outline_rounded,
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'أدخل الاسم الكامل'
                          : null,
                    ),
                    if (isPharmacy) ...[
                      const SizedBox(height: 12),
                      GlassTextField(
                        controller: _pharmacyController,
                        label: 'اسم الصيدلية الرسمي',
                        icon: Icons.storefront_outlined,
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? 'أدخل اسم الصيدلية'
                            : null,
                      ),
                    ],
                    const SizedBox(height: 12),
                    GlassTextField(
                      controller: _phoneController,
                      label: isPharmacy
                          ? 'رقم هاتف / واتساب الصيدلية'
                          : 'رقم الهاتف (اختياري)',
                      icon: Icons.phone_outlined,
                      keyboardType: TextInputType.phone,
                      validator: isPharmacy
                          ? (value) => value == null || value.trim().isEmpty
                                ? 'أدخل رقم التواصل'
                                : null
                          : null,
                    ),
                    const SizedBox(height: 14),
                    GlassContainer(
                      padding: const EdgeInsets.all(14),
                      borderRadius: 18,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(
                                _location == null
                                    ? Icons.location_off_outlined
                                    : Icons.location_on_rounded,
                                color: _location == null
                                    ? AppColors.textMuted
                                    : AppColors.softMint,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _location == null
                                      ? (isPharmacy
                                            ? 'موقع الصيدلية مطلوب لترتيب المسافات'
                                            : 'تحديد موقع افتراضي (يمكن تغييره لاحقاً)')
                                      : (_locationLabel?.isNotEmpty == true
                                            ? _locationLabel!
                                            : 'تم تحديد الموقع بنجاح'),
                                  style: TextStyle(
                                    color: _location == null
                                        ? AppColors.textSecondary
                                        : AppColors.softMint,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_location != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              LocationHelper.formatCoords(_location!),
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          GlassButton(
                            label: _location == null
                                ? 'تحديد الموقع (GPS أو يدوي)'
                                : 'تعديل الموقع',
                            icon: Icons.edit_location_alt_rounded,
                            color: AppColors.royalSapphire,
                            height: 48,
                            onPressed: _openLocationPicker,
                          ),
                        ],
                      ),
                    ),
                    if (isPharmacy) ...[
                      const SizedBox(height: 14),
                      const Text(
                        'طريقة التواصل المتاحة للمرضى',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('واتساب'),
                            selected: _contactType == 'whatsapp',
                            onSelected: (_) =>
                                setState(() => _contactType = 'whatsapp'),
                          ),
                          ChoiceChip(
                            label: const Text('هاتف'),
                            selected: _contactType == 'phone',
                            onSelected: (_) =>
                                setState(() => _contactType = 'phone'),
                          ),
                          ChoiceChip(
                            label: const Text('كلاهما'),
                            selected: _contactType == 'both',
                            onSelected: (_) =>
                                setState(() => _contactType = 'both'),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    GlassContainer(
                      padding: const EdgeInsets.all(14),
                      borderRadius: 18,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Row(
                            children: [
                              Icon(
                                Icons.shield_outlined,
                                color: AppColors.clinicalBlue,
                                size: 20,
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'ربط الجيميل لحفظ حسابك (اختياري)',
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'يمكنك ترك هذه الخانات فارغة والبدء فوراً، أو كتابة بريدك وكلمة مرور لاسترجاع بياناتك لاحقاً من أي هاتف',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 10),
                          GlassTextField(
                            controller: _emailController,
                            label: 'البريد الإلكتروني (Gmail - اختياري)',
                            icon: Icons.email_outlined,
                            keyboardType: TextInputType.emailAddress,
                            validator: (v) {
                              if (v != null &&
                                  v.trim().isNotEmpty &&
                                  !v.contains('@')) {
                                return 'أدخل بريداً إلكترونياً صحيحاً';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 10),
                          GlassTextField(
                            controller: _passwordController,
                            label: 'كلمة مرور للاسترجاع (اختياري)',
                            icon: Icons.lock_outline_rounded,
                            obscureText: _obscurePassword,
                            suffixIcon: IconButton(
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    GlassButton(
                      label: 'حفظ البيانات والبدء',
                      icon: Icons.check_circle_rounded,
                      loading: _loading,
                      onPressed: _save,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleSelectorCard extends StatelessWidget {
  const _RoleSelectorCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: selected
              ? accent.withValues(alpha: 0.20)
              : Colors.white.withValues(alpha: 0.05),
          border: Border.all(
            color: selected ? accent : Colors.white.withValues(alpha: 0.14),
            width: selected ? 1.8 : 1.0,
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              size: 34,
              color: selected ? accent : AppColors.textSecondary,
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 11.5,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
