import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/localization/app_locale.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/location_helper.dart';
import '../../domain/entities/user_profile.dart';
import '../../main.dart';
import 'glass_widgets.dart';
import 'location_picker_sheet.dart';

Future<void> showEditProfileSheet({
  required BuildContext context,
  required UserProfile profile,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _EditProfileSheet(profile: profile),
  );
}

class _EditProfileSheet extends ConsumerStatefulWidget {
  const _EditProfileSheet({required this.profile});

  final UserProfile profile;

  @override
  ConsumerState<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends ConsumerState<_EditProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _pharmacyController;
  late final TextEditingController _phoneController;

  late String _contactType;
  GeoPoint? _location;
  String? _locationLabel;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.profile.fullName);
    _pharmacyController = TextEditingController(
      text: widget.profile.pharmacyName ?? '',
    );
    _phoneController = TextEditingController(text: widget.profile.phone ?? '');
    _contactType = widget.profile.contactType ?? 'both';
    _location = widget.profile.location;
    _locationLabel = widget.profile.locationLabel;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _pharmacyController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _pickLocation() async {
    final result = await showLocationPickerSheet(
      context: context,
      initialLocation: _location,
      initialLabel: _locationLabel,
      title: widget.profile.isPharmacy
          ? AppLocale.text('تعديل موقع الصيدلية', 'Edit pharmacy location')
          : AppLocale.text('تعديل موقعك الافتراضي', 'Edit default location'),
    );
    if (result != null && mounted) {
      setState(() {
        _location = result.location;
        _locationLabel = result.locationLabel;
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    if (widget.profile.isPharmacy && _location == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocale.text(
              'يرجى تحديد موقع الصيدلية أولاً',
              'Please set the pharmacy location first',
            ),
            textDirection: AppLocale.direction,
          ),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final updated = widget.profile.copyWith(
        fullName: _nameController.text.trim(),
        pharmacyName: widget.profile.isPharmacy
            ? _pharmacyController.text.trim()
            : null,
        phone: _phoneController.text.trim().isEmpty
            ? null
            : _phoneController.text.trim(),
        contactType: widget.profile.isPharmacy ? _contactType : null,
        location: _location,
        locationLabel: _locationLabel,
      );

      await ref.read(appRepositoryProvider).saveProfile(updated);
      ref.read(activeProfileProvider.notifier).updateProfile(updated);

      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocale.text(
              'تم تحديث البيانات والموقع بنجاح',
              'Profile and location updated successfully',
            ),
            textDirection: AppLocale.direction,
          ),
        ),
      );
    } catch (error) {
      debugPrint('Profile edit save failed: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocale.text(
              'تعذر حفظ التعديلات حالياً',
              'Could not save changes right now',
            ),
            textDirection: AppLocale.direction,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(AppLocale.deleteAccount),
        content: Text(
          AppLocale.text(
            'سيتم حذف حسابك وبياناتك نهائياً ولا يمكن التراجع.',
            'This will permanently delete your account and data. This cannot be undone.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(AppLocale.text('إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(AppLocale.text('حذف نهائي', 'Delete permanently')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _saving = true);
    try {
      await ref.read(appRepositoryProvider).deleteAccount();
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocale.text(
              'تعذر حذف الحساب حالياً. سجّل الدخول مجدداً وحاول مرة أخرى.',
              'Could not delete the account. Sign in again and retry.',
            ),
            textDirection: AppLocale.direction,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.cardSurface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  AppLocale.text(
                    'تعديل البيانات والموقع',
                    'Edit profile and location',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 16),
                GlassTextField(
                  controller: _nameController,
                  label: AppLocale.text('الاسم الكامل', 'Full name'),
                  icon: Icons.person_outline_rounded,
                  validator: (v) => v == null || v.trim().isEmpty
                      ? AppLocale.text('أدخل الاسم الكامل', 'Enter full name')
                      : null,
                ),
                if (widget.profile.isPharmacy) ...[
                  const SizedBox(height: 12),
                  GlassTextField(
                    controller: _pharmacyController,
                    label: AppLocale.text('اسم الصيدلية', 'Pharmacy name'),
                    icon: Icons.local_pharmacy_outlined,
                    validator: (v) => v == null || v.trim().isEmpty
                        ? AppLocale.text(
                            'أدخل اسم الصيدلية',
                            'Enter pharmacy name',
                          )
                        : null,
                  ),
                ],
                const SizedBox(height: 12),
                GlassTextField(
                  controller: _phoneController,
                  label: widget.profile.isPharmacy
                      ? AppLocale.text(
                          'رقم تواصل الصيدلية',
                          'Pharmacy contact number',
                        )
                      : AppLocale.text(
                          'رقم الهاتف (اختياري)',
                          'Phone number (optional)',
                        ),
                  icon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                  validator: widget.profile.isPharmacy
                      ? (v) => v == null || v.trim().isEmpty
                            ? AppLocale.text(
                                'أدخل رقم التواصل',
                                'Enter contact number',
                              )
                            : null
                      : null,
                ),
                if (widget.profile.isPharmacy) ...[
                  const SizedBox(height: 12),
                  Text(
                    AppLocale.text(
                      'وسيلة التواصل المفضلة للمرضى',
                      'Preferred contact method for patients',
                    ),
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text(AppLocale.text('واتساب', 'WhatsApp')),
                        selected: _contactType == 'whatsapp',
                        onSelected: (_) =>
                            setState(() => _contactType = 'whatsapp'),
                      ),
                      ChoiceChip(
                        label: Text(AppLocale.text('هاتف', 'Phone')),
                        selected: _contactType == 'phone',
                        onSelected: (_) =>
                            setState(() => _contactType = 'phone'),
                      ),
                      ChoiceChip(
                        label: Text(AppLocale.text('كلاهما', 'Both')),
                        selected: _contactType == 'both',
                        onSelected: (_) =>
                            setState(() => _contactType = 'both'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                GlassContainer(
                  padding: const EdgeInsets.all(14),
                  borderRadius: 18,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_rounded,
                            color: AppColors.clinicalBlue,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _location == null
                                  ? AppLocale.text(
                                      'لم يتم تحديد موقع محفوظ بعد',
                                      'No saved location set yet',
                                    )
                                  : (_locationLabel?.isNotEmpty == true
                                        ? _locationLabel!
                                        : LocationHelper.formatCoords(
                                            _location!,
                                          )),
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_location != null &&
                          _locationLabel?.isNotEmpty == true) ...[
                        const SizedBox(height: 4),
                        Text(
                          LocationHelper.formatCoords(_location!),
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _pickLocation,
                        icon: const Icon(Icons.edit_location_alt_rounded),
                        label: Text(
                          _location == null
                              ? AppLocale.text(
                                  'تحديد الموقع الآن',
                                  'Set location now',
                                )
                              : AppLocale.text(
                                  'تغيير أو تعديل الموقع',
                                  'Change or edit location',
                                ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.clinicalBlue,
                          side: BorderSide(
                            color: AppColors.clinicalBlue.withValues(
                              alpha: 0.45,
                            ),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                GlassButton(
                  label: AppLocale.save,
                  icon: Icons.save_rounded,
                  loading: _saving,
                  onPressed: _save,
                ),
                const SizedBox(height: 18),
                Center(
                  child: TextButton(
                    onPressed: _saving ? null : _deleteAccount,
                    child: Text(
                      AppLocale.deleteAccount,
                      style: const TextStyle(
                        color: AppColors.dangerRose,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
