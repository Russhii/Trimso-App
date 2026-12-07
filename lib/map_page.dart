import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';

class MapPickerPage extends StatefulWidget {
  const MapPickerPage({super.key});

  @override
  State<MapPickerPage> createState() => _MapPickerPageState();
}

class _MapPickerPageState extends State<MapPickerPage> {
  final String _locationIqToken = "pk.4c5aaba977d12c75150a75bd3de2809a";

  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();

  LatLng _center = const LatLng(18.5204, 73.8567);
  bool _isMoving = false;
  bool _isLoadingGPS = false;
  List<dynamic> _searchResults = [];
  Timer? _debounce;
<<<<<<< HEAD
  String? _detectedCity;
  String? _detectedState;
  String? _detectedCountry;
=======
>>>>>>> ae3954f (Save local Trimso changes)

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _addressController.dispose();
    _debounce?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _getCurrentLocation() async {
    if (_isLoadingGPS) return;
    setState(() => _isLoadingGPS = true);

    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (mounted) {
        setState(() => _isLoadingGPS = false);
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Please enable location services.')));
      }
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() => _isLoadingGPS = false);
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Location permission is required.')));
        }
        return;
      }
    }

    try {
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.best,
        timeLimit: const Duration(seconds: 20),
      );

      if (mounted) {
        setState(() => _isLoadingGPS = false);
        _moveToLocation(position.latitude, position.longitude);
      }
    } catch (e) {
      debugPrint('GPS error: $e');
      Position? lastPosition = await Geolocator.getLastKnownPosition();
      if (lastPosition != null && mounted) {
        setState(() => _isLoadingGPS = false);
        _moveToLocation(lastPosition.latitude, lastPosition.longitude);
      } else {
        if (mounted) {
          setState(() => _isLoadingGPS = false);
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Unable to get location. Try outdoors.')));
        }
      }
    }
  }

  void _moveToLocation(double lat, double lng) {
    _center = LatLng(lat, lng);
    _mapController.move(_center, 17.0);
    _getAddress(lat, lng);

    if (mounted) {
      setState(() {
        _searchResults = [];
        _searchController.clear();
        FocusScope.of(context).unfocus();
      });
    }
  }

  Future<void> _getAddress(double lat, double lng) async {
    if (!mounted) return;
    setState(() => _addressController.text = "Locating...");

    final url = Uri.parse(
        'https://us1.locationiq.com/v1/reverse.php?key=$_locationIqToken&lat=$lat&lon=$lng&format=json');

    try {
      final response = await http.get(url);

      if (response.statusCode == 200 && mounted) {
        final data = json.decode(response.body);

        if (data['address'] != null) {
          final addr = data['address'];
          List<String> parts = [];

          if (addr['house_number'] != null) {
            parts.add(addr['house_number'].toString());
          }
          if (addr['road'] != null) parts.add(addr['road'].toString());
          if (addr['neighbourhood'] != null) {
            parts.add(addr['neighbourhood'].toString());
          }
          if (addr['suburb'] != null) parts.add(addr['suburb'].toString());

<<<<<<< HEAD
          final city = addr['city'] ?? addr['town'] ?? addr['village'] ?? addr['state_district'];
=======
          final city = addr['city'] ?? addr['town'] ?? addr['village'];
>>>>>>> ae3954f (Save local Trimso changes)
          if (city != null) {
            parts.add(city.toString());
          }
          if (addr['postcode'] != null) parts.add(addr['postcode'].toString());

          String address = parts.isNotEmpty
              ? parts.join(', ')
              : (data['display_name']?.toString() ?? 'Unknown location');

<<<<<<< HEAD
          setState(() {
            _addressController.text = address;
            _detectedCity = city?.toString();
            _detectedState = addr['state']?.toString();
            _detectedCountry = addr['country']?.toString();
          });
=======
          setState(() => _addressController.text = address);
>>>>>>> ae3954f (Save local Trimso changes)
        } else {
          setState(() => _addressController.text =
              data['display_name']?.toString() ?? 'Unknown location');
        }
      } else {
        if (mounted) {
          setState(() => _addressController.text = 'Failed to fetch address');
        }
      }
    } catch (e) {
      debugPrint("LocationIQ Reverse Error: $e");
      if (mounted) {
        setState(() => _addressController.text = 'Data processing error');
      }
    }
  }

  Future<void> _searchPlaces(String query) async {
    if (query.trim().isEmpty) {
      if (mounted) setState(() => _searchResults = []);
      return;
    }

    final url = Uri.parse(
        'https://us1.locationiq.com/v1/search.php?key=$_locationIqToken&q=${Uri.encodeComponent(query)}&format=json&limit=6');

    try {
      final response = await http.get(url);

      if (response.statusCode == 200 && mounted) {
        final data = json.decode(response.body);
        if (data is List) {
          setState(() => _searchResults = data);
        }
      }
    } catch (e) {
      debugPrint('LocationIQ Search error: $e');
    }
  }

  void _onMapPositionChanged(MapCamera camera, bool hasGesture) {
    if (hasGesture) {
      setState(() {
        _isMoving = true;
        _addressController.text = "Locating...";
      });

      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 800), () {
        if (mounted) {
          setState(() => _isMoving = false);
          _center = camera.center;
          _getAddress(_center.latitude, _center.longitude);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = size.width;
    final height = size.height;
    final padding = MediaQuery.paddingOf(context);

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: 17.0,
              onPositionChanged: _onMapPositionChanged,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate:
                    'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.app.trimso',
              ),
            ],
          ),
          Center(
            child: Padding(
              padding:
                  EdgeInsets.only(bottom: (height * 0.05).clamp(30.0, 50.0)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(
                        horizontal: (width * 0.03).clamp(10.0, 16.0),
                        vertical: (height * 0.01).clamp(6.0, 10.0)),
                    decoration: BoxDecoration(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: const [
                        BoxShadow(color: Colors.black38, blurRadius: 6),
                      ],
                    ),
                    child: Text(
                      _isMoving ? "Move to pin..." : "Exact spot",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: (width * 0.03).clamp(10.0, 12.0),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  SizedBox(height: height * 0.01),
                  Icon(Icons.location_on,
                      size: (width * 0.12).clamp(40.0, 56.0),
                      color: Colors.redAccent),
                ],
              ),
            ),
          ),
          Positioned(
            bottom: (height * 0.35).clamp(240.0, 320.0),
            right: (width * 0.04).clamp(16.0, 24.0),
            child: FloatingActionButton(
              backgroundColor: Colors.white,
              elevation: 6,
              onPressed: _isLoadingGPS ? null : _getCurrentLocation,
              child: _isLoadingGPS
                  ? SizedBox(
                      width: (width * 0.06).clamp(20.0, 28.0),
                      height: (width * 0.06).clamp(20.0, 28.0),
                      child: const SpinKitPulsingGrid(
                          color: Colors.teal, size: 24.0),
                    )
                  : const Icon(Icons.my_location, color: Colors.black87),
            ),
          ),
          Positioned(
            top: padding.top + (height * 0.02).clamp(10.0, 20.0),
            left: 0,
            right: 0,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 800),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                      horizontal: (width * 0.04).clamp(16.0, 24.0)),
                  child: Column(
                    children: [
                      Card(
                        elevation: 8,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                        child: TextField(
                          controller: _searchController,
                          style: TextStyle(
                              fontSize: (width * 0.04).clamp(14.0, 16.0)),
                          decoration: InputDecoration(
                            hintText: 'Search for a location...',
                            hintStyle: TextStyle(
                                fontSize: (width * 0.035).clamp(13.0, 15.0)),
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: _searchController.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear),
                                    onPressed: () {
                                      _searchController.clear();
                                      if (mounted) {
                                        setState(() => _searchResults = []);
                                      }
                                    },
                                  )
                                : null,
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(
                                horizontal: (width * 0.04).clamp(14.0, 20.0),
                                vertical: (height * 0.02).clamp(12.0, 18.0)),
                          ),
                          onChanged: (value) {
                            _debounce?.cancel();
                            _debounce = Timer(const Duration(milliseconds: 600),
                                () => _searchPlaces(value));
                          },
                        ),
                      ),
                      if (_searchResults.isNotEmpty)
                        Container(
                          margin: EdgeInsets.only(top: height * 0.01),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: const [
                              BoxShadow(color: Colors.black26, blurRadius: 8),
                            ],
                          ),
                          constraints: BoxConstraints(
                              maxHeight: (height * 0.3).clamp(150.0, 250.0)),
                          child: ListView.separated(
                            padding: EdgeInsets.zero,
                            shrinkWrap: true,
                            itemCount: _searchResults.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final place = _searchResults[index];
                              final displayName =
                                  place['display_name'] ?? 'Unknown location';
                              final addressParts = displayName.split(',');

                              final mainText = addressParts.isNotEmpty
                                  ? addressParts.first.trim()
                                  : displayName;
                              final subtitle = addressParts.length > 1
                                  ? addressParts.sublist(1).join(',').trim()
                                  : '';

                              return ListTile(
                                title: Text(mainText,
                                    style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize:
                                            (width * 0.035).clamp(13.0, 16.0))),
                                subtitle: subtitle.isNotEmpty
                                    ? Text(
                                        subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontSize: (width * 0.03)
                                                .clamp(11.0, 13.0)),
                                      )
                                    : null,
                                onTap: () {
                                  final lat =
                                      double.tryParse(place['lat'] ?? '');
                                  final lon =
                                      double.tryParse(place['lon'] ?? '');
                                  if (lat != null && lon != null) {
                                    _moveToLocation(lat, lon);
                                  }
                                },
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: Container(
                padding: EdgeInsets.fromLTRB(
                    (width * 0.05).clamp(16.0, 24.0),
                    (height * 0.03).clamp(20.0, 32.0),
                    (width * 0.05).clamp(16.0, 24.0),
                    (height * 0.04).clamp(24.0, 40.0)),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black26,
                        blurRadius: 12,
                        offset: Offset(0, -6)),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'SELECTED LOCATION',
                      style: TextStyle(
                          color: Colors.grey,
                          fontSize: (width * 0.03).clamp(11.0, 13.0),
                          fontWeight: FontWeight.bold),
                    ),
                    SizedBox(height: height * 0.015),
                    TextFormField(
                      controller: _addressController,
                      minLines: 1,
                      maxLines: 3,
                      style: TextStyle(
                          fontSize: (width * 0.04).clamp(14.0, 16.0),
                          fontWeight: FontWeight.w600),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding:
                            EdgeInsets.all((width * 0.035).clamp(12.0, 16.0)),
                        border: const OutlineInputBorder(
                            borderRadius:
                                BorderRadius.all(Radius.circular(12))),
                        hintText: 'Add flat/suite number or additional details',
                        hintStyle: TextStyle(
                            fontSize: (width * 0.035).clamp(13.0, 15.0)),
                      ),
                    ),
                    SizedBox(height: height * 0.03),
                    SizedBox(
                      width: double.infinity,
                      height: (height * 0.07).clamp(50.0, 60.0),
                      child: ElevatedButton(
                        onPressed: (_isMoving || _isLoadingGPS)
                            ? null
                            : () {
                                Navigator.pop(context, {
                                  'address': _addressController.text.trim(),
                                  'lat': _center.latitude,
                                  'lng': _center.longitude,
<<<<<<< HEAD
                                  'city': _detectedCity,
                                  'state': _detectedState,
                                  'country': _detectedCountry,
=======
>>>>>>> ae3954f (Save local Trimso changes)
                                });
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.black,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                          elevation: 4,
                        ),
                        child: Text(
                          'Confirm Location',
                          style: TextStyle(
                              fontSize: (width * 0.04).clamp(14.0, 16.0),
                              fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
