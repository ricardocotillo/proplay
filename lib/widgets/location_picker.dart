// CupertinoTheme from Flutter's library: the third-party card reads that one.
// ignore_for_file: deprecated_member_use
import 'package:flutter/cupertino.dart' show CupertinoTheme;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:map_location_picker/map_location_picker.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import 'package:proplay/theme/app_colors.dart';
import 'package:proplay/theme/map_theme.dart';
import 'package:proplay/utils/constants.dart';
import 'package:proplay/utils/district_utils.dart';

/// Spanish copy for the third-party picker (it ships English defaults).
const kPickerStrings = MapLocationPickerStrings(
  loadingAddress: 'Cargando dirección...',
  loadingAddressSubtitle: 'Obteniendo detalles de la ubicación.',
  confirmAddress: 'Confirmar dirección',
  noAddressFound: 'No se encontró la dirección',
  mapTypeTooltip: 'Tipo de mapa',
  mapTypeTitle: 'Tipo de mapa',
  mapTypeMessage: 'Elige el tipo de mapa que quieres ver.',
  mapTypeNormal: 'Mapa estándar',
  mapTypeSatellite: 'Mapa satelital',
  mapTypeTerrain: 'Mapa de relieve',
  mapTypeHybrid: 'Mapa híbrido',
  cancel: 'Cancelar',
  nearbyPlacesCount: _matchingAddresses,
  nearbyPlacesTitle: _matchingAddresses,
  loadingNearbyPlaces: 'Cargando direcciones...',
  tapToSelect: 'Toca para seleccionar',
  searchHint: 'Buscar ubicación...',
);

String _matchingAddresses(int count) =>
    count == 1 ? '1 dirección coincidente' : '$count direcciones coincidentes';

/// Data class for location selection result
class LocationResult {
  final double lat;
  final double lng;
  final String? address;

  /// District (e.g. "Miraflores"), when the geocoder provides one.
  final String? district;

  const LocationResult({
    required this.lat,
    required this.lng,
    this.address,
    this.district,
  });
}

/// A reusable location picker widget that uses the user's current location
/// as the initial position, with fallback to last known location and Lima default.
class LocationPicker extends StatefulWidget {
  /// Called when the user selects a location and taps next
  final void Function(LocationResult result) onLocationSelected;

  /// Initial latitude if user already selected a location
  final double? initialLat;

  /// Initial longitude if user already selected a location
  final double? initialLng;

  const LocationPicker({
    super.key,
    required this.onLocationSelected,
    this.initialLat,
    this.initialLng,
  });

  @override
  State<LocationPicker> createState() => _LocationPickerState();
}

class _LocationPickerState extends State<LocationPicker> {
  static const LatLng _limaDefault = LatLng(-12.0464, -77.0428);

  late final Future<LatLng> _initialPositionFuture;

  /// Shared by the map and the card below it. The config is kept too: a new
  /// instance makes the package notify the card mid-build.
  MapLocationPickerController? _controller;
  MapLocationPickerConfig? _config;

  @override
  void initState() {
    super.initState();
    _initialPositionFuture = _getInitialPosition();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<LatLng> _getInitialPosition() async {
    // If user already selected a location, use that
    if (widget.initialLat != null && widget.initialLng != null) {
      return LatLng(widget.initialLat!, widget.initialLng!);
    }

    // Try current position first (with broad catch for web JS errors)
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 10),
        ),
      );
      return LatLng(position.latitude, position.longitude);
    } catch (e) {
      debugPrint('Error getting current position: $e');
    }

    // getLastKnownPosition is not supported on web - skip on web platform
    if (!kIsWeb) {
      try {
        final position = await Geolocator.getLastKnownPosition();
        if (position != null) {
          return LatLng(position.latitude, position.longitude);
        }
      } catch (e) {
        debugPrint('Error getting last known position: $e');
      }
    }

    return _limaDefault;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<LatLng>(
      future: _initialPositionFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final initialPosition = snapshot.data ?? _limaDefault;
        final apiKey = AppConstants.googleMapsApiKey;

        if (apiKey.isEmpty) {
          return const Center(
            child: Text('Error: Google Maps API key is missing'),
          );
        }

        final newConfig = MapLocationPickerConfig(
          apiKey: apiKey,
          mapStyle: kDarkMapStyle,
          strings: kPickerStrings,
          fabTooltip: 'Mi ubicación',
          initialPosition: initialPosition,
          // The card sits below the map so it never covers the Google logo and
          // terms link, and the buttons move up for the same reason.
          bottomCardBuilder: (_, _, _, _, _, _, _) => const SizedBox.shrink(),
          floatingControlsPosition: FloatingControlsPosition.topEnd,
          onNext: (result) {
            if (result != null && result.geometry != null) {
              widget.onLocationSelected(
                LocationResult(
                  lat: result.geometry!.location.lat,
                  lng: result.geometry!.location.lng,
                  address: result.formattedAddress,
                  district: districtFromComponents([
                    for (final c in result.addressComponents ?? [])
                      (
                        name: c.longName ?? '',
                        types: List<String>.from(c.types),
                      ),
                  ]),
                ),
              );
            }
          },
        );
        final searchConfig = SearchConfig(apiKey: apiKey, hideOnEmpty: true);

        return MapDarkTheme(
          // A context under the dark theme: the card and its sheets read it.
          child: Builder(
            builder: (context) =>
                _buildPicker(context, newConfig, searchConfig),
          ),
        );
      },
    );
  }

  Widget _buildPicker(
    BuildContext context,
    MapLocationPickerConfig newConfig,
    SearchConfig searchConfig,
  ) {
    final config = _config ??= newConfig;
    // Initialised here, before the card listens, for the same reason.
    final controller = _controller ??= MapLocationPickerController(
      config: config,
    )..initialise();
    // The package's bottom sheets don't intercept pointers, so on web a tap on
    // one also reaches the map under it. Cover the map while a sheet is open.
    final sheetOpen = ModalRoute.of(context)?.isCurrent == false;
    return PickerLayout(
      map: Stack(
        fit: StackFit.expand,
        children: [
          MapLocationPicker(
            config: config,
            searchConfig: searchConfig,
            controller: controller,
          ),
          if (sheetOpen) PointerInterceptor(child: const SizedBox.expand()),
        ],
      ),
      // This context, not one inside the card: the card's sheets must inherit
      // the picker theme, without the card's brand red.
      card: ListenableBuilder(
        listenable: controller,
        builder: (_, _) => defaultBottomCard(
          context,
          controller.result,
          controller.address,
          controller.isLoading,
          controller.results,
          config,
          controller.confirm,
          onResultSelected: controller.selectResult,
        ),
      ),
    );
  }
}

/// The map with the address card below it.
class PickerLayout extends StatelessWidget {
  final Widget map;
  final Widget card;

  const PickerLayout({super.key, required this.map, required this.card});

  @override
  Widget build(BuildContext context) {
    // Rebuilds when the keyboard resizes the body.
    return LayoutBuilder(
      builder: (context, constraints) {
        // Read from the view: the screen's Scaffold consumes the inset.
        final keyboardOpen = View.of(context).viewInsets.bottom > 0;
        return Column(
          children: [
            Expanded(child: map),
            if (!keyboardOpen)
              // Large text scrolls the card instead of squeezing the map out.
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: constraints.maxHeight / 2,
                ),
                child: SingleChildScrollView(
                  child: CupertinoTheme(
                    data: CupertinoTheme.of(context)
                        .copyWith(primaryColor: AppColors.brand),
                    child: card,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
