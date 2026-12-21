import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_widgets.dart';

/// Reverse-geocodes [lat]/[lng] into a readable street/city/PIN address via
/// OpenStreetMap Nominatim (with BigDataCloud fallback), falling back to
/// formatted coordinates only if offline.
Future<String> reverseGeocodeCoordinates(double lat, double lng) async {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 6),
    ),
  );
  try {
    final res = await dio.get<Map<String, dynamic>>(
      'https://nominatim.openstreetmap.org/reverse',
      queryParameters: {
        'format': 'jsonv2',
        'lat': lat,
        'lon': lng,
        'addressdetails': 1,
      },
      options: Options(
        headers: {
          'User-Agent': 'FieldOpsPro/1.0 (https://fieldops.io)',
          'Accept-Language': 'en',
        },
      ),
    );
    final data = res.data;
    final addr = data?['address'] as Map<String, dynamic>?;
    final parts = [
      addr?['road'] ?? addr?['neighbourhood'] ?? addr?['suburb'],
      addr?['city_district'] ?? addr?['city'] ?? addr?['town'],
      addr?['state'],
      addr?['postcode'],
    ].whereType<String>().where((s) => s.trim().isNotEmpty).toList();

    if (parts.isNotEmpty) return parts.join(', ');
    final display = data?['display_name'] as String?;
    if (display != null && display.trim().isNotEmpty) return display;
  } catch (_) {
    // Try secondary free reverse-geocoding endpoint below.
  }

  try {
    final res = await dio.get<Map<String, dynamic>>(
      'https://api.bigdatacloud.net/data/reverse-geocode-client',
      queryParameters: {
        'latitude': lat,
        'longitude': lng,
        'localityLanguage': 'en',
      },
    );
    final data = res.data;
    final parts = [
      data?['locality'],
      data?['city'],
      data?['principalSubdivision'],
      data?['postcode'],
    ].whereType<String>().where((s) => s.trim().isNotEmpty).toSet().toList();
    if (parts.isNotEmpty) return parts.join(', ');
  } catch (_) {
    // Fall back to coordinates below.
  } finally {
    dio.close();
  }
  return 'Pinned (${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)})';
}

/// Opens a full-height Google Map sheet where the user can drag the map or
/// snap to live GPS to pick a service address manually.
Future<String?> showMapLocationPicker(BuildContext context) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const _MapLocationPickerSheet(),
    );

class _MapLocationPickerSheet extends StatefulWidget {
  const _MapLocationPickerSheet();

  @override
  State<_MapLocationPickerSheet> createState() =>
      _MapLocationPickerSheetState();
}

class _MapLocationPickerSheetState extends State<_MapLocationPickerSheet> {
  static const _defaultCenter = LatLng(28.6315, 77.2167); // Connaught Place

  final _dio = Dio();
  GoogleMapController? _mapController;
  LatLng _picked = _defaultCenter;
  String _address = 'Move map or tap to select address';
  bool _resolving = false;
  bool _locatingGps = false;

  @override
  void initState() {
    super.initState();
    _resolveAddress(_picked);
    _snapToGps(silent: true);
  }

  @override
  void dispose() {
    _mapController?.dispose();
    _dio.close();
    super.dispose();
  }

  Future<void> _snapToGps({bool silent = false}) async {
    if (_locatingGps) return;
    setState(() => _locatingGps = true);
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && !silent) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      final target = LatLng(pos.latitude, pos.longitude);
      if (!mounted) return;
      setState(() => _picked = target);
      await _mapController?.animateCamera(CameraUpdate.newLatLngZoom(target, 16));
      await _resolveAddress(target);
    } catch (_) {
      // Keep current map center if GPS is unavailable on the device/emulator.
    } finally {
      if (mounted) setState(() => _locatingGps = false);
    }
  }

  Future<void> _resolveAddress(LatLng target) async {
    setState(() => _resolving = true);
    final formatted = await reverseGeocodeCoordinates(
      target.latitude,
      target.longitude,
    );
    if (mounted) {
      setState(() {
        _address = formatted;
        _resolving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.78,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Pick location on Google Map',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                GoogleMap(
                  initialCameraPosition: CameraPosition(
                    target: _picked,
                    zoom: 15,
                  ),
                  myLocationEnabled: false,
                  myLocationButtonEnabled: false,
                  zoomControlsEnabled: false,
                  onMapCreated: (c) => _mapController = c,
                  onCameraMove: (pos) => _picked = pos.target,
                  onCameraIdle: () => _resolveAddress(_picked),
                  onTap: (latLng) {
                    _picked = latLng;
                    _mapController?.animateCamera(
                      CameraUpdate.newLatLng(latLng),
                    );
                  },
                ),
                IgnorePointer(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 34),
                    child: Icon(
                      Icons.location_pin,
                      size: 44,
                      color: primary,
                    ),
                  ),
                ),
                Positioned(
                  right: 14,
                  bottom: 14,
                  child: FloatingActionButton.small(
                    heroTag: 'gps_snap_fab',
                    backgroundColor: Colors.white,
                    foregroundColor: primary,
                    onPressed: _locatingGps ? null : () => _snapToGps(),
                    child: _locatingGps
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location_rounded),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(Icons.place_outlined, size: 18, color: primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _resolving ? 'Resolving address…' : _address,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                AppButton(
                  label: 'Confirm this address',
                  icon: Icons.check_rounded,
                  onPressed: _resolving
                      ? null
                      : () => Navigator.pop(context, _address),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
