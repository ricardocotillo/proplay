import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:map_location_picker/map_location_picker.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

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

/// Map padding that keeps the Google logo and terms link above the bottom card,
/// as the Maps terms require. Android/iOS only: web puts the card below the map.
const double kPickerMapBottomInset = 200;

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

  /// Web only: shared by the map and the card placed below it. The config is
  /// kept too: a new instance makes the package notify the card mid-build.
  MapLocationPickerController? _controller;
  MapLocationPickerConfig? _webConfig;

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

        final config = MapLocationPickerConfig(
          apiKey: apiKey,
          mapStyle: kDarkMapStyle,
          strings: kPickerStrings,
          fabTooltip: 'Mi ubicación',
          // The card also pads for the system navigation bar.
          mapBottomInset:
              kPickerMapBottomInset + MediaQuery.paddingOf(context).bottom,
          initialPosition: initialPosition,
          // On web the card sits below the map (see _buildWebPicker), and the
          // buttons move up so they don't cover the terms link.
          bottomCardBuilder: kIsWeb
              ? (_, _, _, _, _, _, _) => const SizedBox.shrink()
              : null,
          floatingControlsPosition: kIsWeb
              ? FloatingControlsPosition.topEnd
              : FloatingControlsPosition.bottomEnd,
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
          child: kIsWeb
              ? _buildWebPicker(context, config, searchConfig)
              : MapLocationPicker(config: config, searchConfig: searchConfig),
        );
      },
    );
  }

  /// `google_maps_flutter_web` ignores map padding, so the package's card would
  /// cover the Google logo and terms link. The card goes below the map instead.
  Widget _buildWebPicker(
    BuildContext context,
    MapLocationPickerConfig newConfig,
    SearchConfig searchConfig,
  ) {
    final config = _webConfig ??= newConfig;
    // Initialised here, before the card listens, for the same reason.
    final controller = _controller ??= MapLocationPickerController(
      config: config,
    )..initialise();
    // The package's bottom sheets don't intercept pointers, so on web a tap on
    // one also reaches the map under it. Cover the map while a sheet is open.
    final sheetOpen = ModalRoute.of(context)?.isCurrent == false;
    return Column(
      children: [
        Expanded(
          child: Stack(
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
        ),
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) => MediaQuery.viewInsetsOf(context).bottom > 0
              ? const SizedBox.shrink()
              : defaultBottomCard(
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
      ],
    );
  }
}
