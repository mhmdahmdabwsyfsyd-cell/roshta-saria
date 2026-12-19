import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/localization/app_locale.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/location_helper.dart';
import '../../data/services/api_service.dart';
import '../../main.dart';
import 'glass_widgets.dart';

class SelectedLocationResult {
  const SelectedLocationResult({
    required this.location,
    this.locationLabel,
  });

  final GeoPoint location;
  final String? locationLabel;
}

Future<SelectedLocationResult?> showLocationPickerSheet({
  required BuildContext context,
  GeoPoint? initialLocation,
  String? initialLabel,
  String? title,
}) {
  return showModalBottomSheet<SelectedLocationResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _LocationPickerSheet(
      initialLocation: initialLocation,
      initialLabel: initialLabel,
      title:
          title ??
          AppLocale.text('تحديد أو تعديل الموقع', 'Set or edit location'),
    ),
  );
}

class _LocationPickerSheet extends ConsumerStatefulWidget {
  const _LocationPickerSheet({
    this.initialLocation,
    this.initialLabel,
    required this.title,
  });

  final GeoPoint? initialLocation;
  final String? initialLabel;
  final String title;

  @override
  ConsumerState<_LocationPickerSheet> createState() =>
      _LocationPickerSheetState();
}

class _LocationPickerSheetState extends ConsumerState<_LocationPickerSheet> {
  late final TextEditingController _labelController;
  late final TextEditingController _mapsInputController;
  late final TextEditingController _latController;
  late final TextEditingController _lngController;

  GeoPoint? _selectedLocation;
  bool _gpsLoading = false;
  bool _addressLoading = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _selectedLocation = widget.initialLocation;
    _labelController = TextEditingController(text: widget.initialLabel ?? '');
    _mapsInputController = TextEditingController();
    _latController = TextEditingController(
      text: widget.initialLocation?.latitude.toStringAsFixed(6) ?? '',
    );
    _lngController = TextEditingController(
      text: widget.initialLocation?.longitude.toStringAsFixed(6) ?? '',
    );
  }

  @override
  void dispose() {
    _labelController.dispose();
    _mapsInputController.dispose();
    _latController.dispose();
    _lngController.dispose();
    super.dispose();
  }

  Future<void> _fetchAddressForLocation(GeoPoint point) async {
    setState(() => _addressLoading = true);
    try {
      final address = await ref
          .read(apiServiceProvider)
          .reverseGeocode(
            latitude: point.latitude,
            longitude: point.longitude,
          );
      if (!mounted) return;
      if (address != null && address.isNotEmpty) {
        setState(() {
          _labelController.text = address;
        });
      }
    } catch (_) {
      // في حال فشل جلب العنوان النصي، تظل الإحداثيات صالحة ويمكن للمستخدم كتابة العنوان يدوياً
    } finally {
      if (mounted) setState(() => _addressLoading = false);
    }
  }

  Future<void> _detectGps() async {
    setState(() {
      _gpsLoading = true;
      _errorText = null;
    });
    try {
      final pos = await ref.read(appRepositoryProvider).getCurrentLocation();
      if (!mounted) return;
      final point = GeoPoint(pos.latitude, pos.longitude);
      setState(() {
        _selectedLocation = point;
        _latController.text = point.latitude.toStringAsFixed(6);
        _lngController.text = point.longitude.toStringAsFixed(6);
      });
      await _fetchAddressForLocation(point);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorText = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _gpsLoading = false);
    }
  }

  void _parsePastedLink(String value) {
    final parsed = LocationHelper.parseLocationInput(value);
    if (parsed != null) {
      setState(() {
        _selectedLocation = parsed;
        _latController.text = parsed.latitude.toStringAsFixed(6);
        _lngController.text = parsed.longitude.toStringAsFixed(6);
        _errorText = null;
      });
      _fetchAddressForLocation(parsed);
    }
  }

  void _syncManualCoords() {
    final lat = double.tryParse(_latController.text.trim());
    final lng = double.tryParse(_lngController.text.trim());
    if (lat != null &&
        lng != null &&
        lat >= -90 &&
        lat <= 90 &&
        lng >= -180 &&
        lng <= 180) {
      setState(() {
        _selectedLocation = GeoPoint(lat, lng);
        _errorText = null;
      });
    }
  }

  Future<void> _openGoogleMapsToPick() async {
    final lat = _selectedLocation?.latitude ?? 30.0444;
    final lng = _selectedLocation?.longitude ?? 31.2357;
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _confirm() {
    _syncManualCoords();
    if (_selectedLocation == null) {
      setState(() {
        _errorText = AppLocale.text(
          'يرجى تحديد الموقع تلقائياً أو لصق رابط/إحداثيات صحيحة',
          'Please detect GPS location or paste valid coordinates / Google Maps link',
        );
      });
      return;
    }
    final label = _labelController.text.trim();
    Navigator.of(context).pop(
      SelectedLocationResult(
        location: _selectedLocation!,
        locationLabel: label.isEmpty ? null : label,
      ),
    );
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
                widget.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                AppLocale.text(
                  'يمكنك استخدام GPS الحالي أو لصق رابط موقع من خرائط جوجل وسيتم جلب العنوان تلقائياً',
                  'Use current GPS or paste a Google Maps link and the address will be fetched automatically',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 16),
              GlassButton(
                label: AppLocale.text(
                  'تحديد موقعي الحالي تلقائياً (GPS)',
                  'Detect my current location (GPS)',
                ),
                icon: Icons.my_location_rounded,
                color: AppColors.royalSapphire,
                loading: _gpsLoading,
                onPressed: _detectGps,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: GlassTextField(
                      controller: _mapsInputController,
                      label: AppLocale.text(
                        'لصق رابط خرائط جوجل أو إحداثيات',
                        'Paste Google Maps link or coordinates',
                      ),
                      hint: AppLocale.text(
                        'مثال: 30.0444, 31.2357 أو رابط Maps',
                        'Example: 30.0444, 31.2357 or Maps URL',
                      ),
                      icon: Icons.link_rounded,
                      onChanged: _parsePastedLink,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _openGoogleMapsToPick,
                    tooltip: AppLocale.text(
                      'فتح خرائط جوجل',
                      'Open Google Maps',
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.10),
                      foregroundColor: AppColors.clinicalBlue,
                      minimumSize: const Size(52, 54),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: const Icon(Icons.map_outlined),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: GlassTextField(
                      controller: _latController,
                      label: AppLocale.text('خط العرض (Lat)', 'Latitude (Lat)'),
                      icon: Icons.explore_outlined,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      onChanged: (_) => _syncManualCoords(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GlassTextField(
                      controller: _lngController,
                      label: AppLocale.text(
                        'خط الطول (Lng)',
                        'Longitude (Lng)',
                      ),
                      icon: Icons.explore_outlined,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      onChanged: (_) => _syncManualCoords(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              GlassTextField(
                controller: _labelController,
                label: AppLocale.text(
                  'وصف العنوان (يُجلب تلقائياً أو يُعدل يدوياً)',
                  'Address label (auto-fetched or manual)',
                ),
                hint: AppLocale.text(
                  'مثال: شارع أحمد عرابي بجوار البنك',
                  'Example: Main Street next to Central Bank',
                ),
                icon: Icons.place_outlined,
                suffixIcon: _addressLoading
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.softMint,
                          ),
                        ),
                      )
                    : (_selectedLocation != null
                          ? IconButton(
                              tooltip: AppLocale.text(
                                'جلب العنوان من الإحداثيات',
                                'Fetch address from coordinates',
                              ),
                              icon: const Icon(
                                Icons.travel_explore_rounded,
                                color: AppColors.clinicalBlue,
                              ),
                              onPressed: () {
                                _syncManualCoords();
                                if (_selectedLocation != null) {
                                  _fetchAddressForLocation(_selectedLocation!);
                                }
                              },
                            )
                          : null),
              ),
              if (_selectedLocation != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primaryEmerald.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.primaryEmerald.withValues(alpha: 0.40),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.verified_rounded,
                        color: AppColors.softMint,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          AppLocale.text(
                            'الإحداثيات المعتمدة: ${LocationHelper.formatCoords(_selectedLocation!)}',
                            'Confirmed coordinates: ${LocationHelper.formatCoords(_selectedLocation!)}',
                          ),
                          style: const TextStyle(
                            color: AppColors.softMint,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (_errorText != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errorText!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.dangerRose,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              GlassButton(
                label: AppLocale.text(
                  'اعتماد وحفظ الموقع',
                  'Confirm and save location',
                ),
                icon: Icons.check_circle_rounded,
                onPressed: _confirm,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
