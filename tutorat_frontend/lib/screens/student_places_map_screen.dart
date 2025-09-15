// import 'package:flutter/material.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' as ll;
import '../services/api_service.dart';
import '../models/place.dart';

class StudentPlacesMapScreen extends StatefulWidget {
  const StudentPlacesMapScreen({super.key});

  @override
  State<StudentPlacesMapScreen> createState() => _StudentPlacesMapScreenState();
}

class _StudentPlacesMapScreenState extends State<StudentPlacesMapScreen> {
  final _placesSvc = PlacesService();

  ll.LatLng? _center;
  List<Place> _places = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      // Localisation
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        _center = const ll.LatLng(45.5017, -73.5673); // Montréal
      } else {
        final pos = await Geolocator.getCurrentPosition();
        _center = ll.LatLng(pos.latitude, pos.longitude);
      }

      // POI via Overpass
      final list = await _placesSvc.fetchNearbyOSM(lat: _center!.latitude, lon: _center!.longitude, radiusMeters: 2000);
      setState(() {
        _places = list;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_center == null) return const Scaffold(body: Center(child: Text('No location')));

    final markers = <Marker>[
      // Position de l’utilisateur (si autorisée)
      Marker(
        point: _center!,
        width: 40, height: 40,
        child: const Icon(Icons.my_location, color: Colors.blue),
      ),
      // Lieux calmes
      ..._places.map((p) => Marker(
        point: ll.LatLng(p.lat, p.lon),
        width: 48, height: 48,
        child: Tooltip(
          message: '${p.name}\n${p.type}${p.address != null ? "\n${p.address}" : ""}',
          child: const Icon(Icons.location_on, color: Colors.red),
        ),
      )),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Lieux calmes à proximité')),
      body: FlutterMap(
        options: MapOptions(
          initialCenter: _center!,
          initialZoom: 14,
        ),
        children: [
          // Tuile OSM gratuite (respecte la fair-use)
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.example.tutorat',
          ),
          MarkerLayer(markers: markers),
        ],
      ),
    );
  }
}
