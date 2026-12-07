import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../models/place_model.dart';
import '../services/place_service.dart';
import '../widgets/animations/page_transitions.dart';
import 'place_detail_screen.dart';

const _districts = ['Bandarban', 'Rangamati', 'Khagrachhari'];
const _hillTractsCenter = LatLng(22.55, 92.15);

class MapScreen extends StatefulWidget {
  const MapScreen({super.key, this.initialDistrict});

  final String? initialDistrict;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _mapController = MapController();
  final _placeService = PlaceService();
  List<PlaceModel> _places = [];
  String? _district;
  String? _error;
  LatLng? _myLocation;
  bool _loading = true;
  bool _mapReady = false;
  bool _locating = false;

  List<PlaceModel> get _visiblePlaces => _places
      .where(
        (place) =>
            (_district == null || place.district == _district) &&
            place.location != null,
      )
      .toList();

  @override
  void initState() {
    super.initState();
    _district = widget.initialDistrict;
    _loadPlaces();
  }

  Future<void> _loadPlaces() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final places = await _placeService.fetchAllPlaces();
      if (!mounted) return;
      setState(() {
        _places = places;
        _loading = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitToPlaces());
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  void _fitToPlaces() {
    if (!_mapReady) return;
    final places = _visiblePlaces;
    if (places.isEmpty) {
      _mapController.move(_hillTractsCenter, 8.5);
      return;
    }
    if (places.length == 1) {
      _mapController.move(places.single.location!, 12.5);
      return;
    }

    final bounds = LatLngBounds.fromPoints(
      places.map((place) => place.location!).toList(),
    );
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: bounds,
        padding: const EdgeInsets.all(56),
        maxZoom: 13,
      ),
    );
  }

  Future<void> _showMyLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _showMessage('Location services are disabled.');
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        _showMessage('Location permission was denied.');
        return;
      }
      if (permission == LocationPermission.deniedForever) {
        _showMessage('Location permission is disabled in app settings.');
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (!mounted) return;
      final location = LatLng(position.latitude, position.longitude);
      setState(() => _myLocation = location);
      _mapController.move(location, 14);
    } on Exception catch (error) {
      _showMessage('Could not get your location: $error');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _showPlace(PlaceModel place) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final fee = place.entryFee == null
            ? 'Not listed'
            : place.entryFee == 0
            ? 'Free'
            : '৳${place.entryFee}';
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Hero(
                  tag: 'map-place-${place.district}-${place.name}',
                  child: Material(
                    type: MaterialType.transparency,
                    child: Text(
                      place.name,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text('${place.district} • ${place.category}'),
                const SizedBox(height: 4),
                Text('Entry fee: $fee'),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: () {
                      Navigator.of(sheetContext).push(
                        FadeSlidePageRoute<void>(
                          builder: (_) => PlaceDetailScreen(place: place),
                        ),
                      );
                    },
                    child: const Text('Details'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final places = _visiblePlaces;
    return Scaffold(
      appBar: AppBar(title: const Text('Places map')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Could not load places.\n$_error'),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _loadPlaces,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          : places.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _district == null
                      ? 'No places have map coordinates yet.'
                      : 'No places with map coordinates in $_district.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _hillTractsCenter,
                    initialZoom: 8.5,
                    onMapReady: () {
                      _mapReady = true;
                      _fitToPlaces();
                    },
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.example.paharpath',
                    ),
                    MarkerLayer(
                      markers: [
                        for (final place in places)
                          Marker(
                            point: place.location!,
                            width: 44,
                            height: 48,
                            child: IconButton(
                              tooltip: place.name,
                              onPressed: () => _showPlace(place),
                              icon: const Icon(
                                Icons.location_on,
                                color: Color(0xFF1B5E20),
                                size: 38,
                              ),
                            ),
                          ),
                        if (_myLocation != null)
                          Marker(
                            point: _myLocation!,
                            width: 28,
                            height: 28,
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.blue,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 3,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black26,
                                    blurRadius: 5,
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    RichAttributionWidget(
                      attributions: [
                        TextSourceAttribution('OpenStreetMap contributors'),
                      ],
                    ),
                  ],
                ),
                Positioned(
                  top: 12,
                  left: 12,
                  right: 12,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: DropdownButton<String?>(
                        value: _district,
                        isExpanded: true,
                        underline: const SizedBox.shrink(),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('All districts'),
                          ),
                          ..._districts.map(
                            (district) => DropdownMenuItem<String?>(
                              value: district,
                              child: Text(district),
                            ),
                          ),
                        ],
                        onChanged: (district) {
                          setState(() => _district = district);
                          WidgetsBinding.instance.addPostFrameCallback(
                            (_) => _fitToPlaces(),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 16,
                  bottom: 28,
                  child: FloatingActionButton(
                    tooltip: 'My location',
                    onPressed: _locating ? null : _showMyLocation,
                    child: _locating
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location),
                  ),
                ),
              ],
            ),
    );
  }
}
