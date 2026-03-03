import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      home: LocationTestPage(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class LocationTestPage extends StatefulWidget {
  const LocationTestPage({super.key});

  @override
  State<LocationTestPage> createState() => _LocationTestPageState();
}

class _LocationTestPageState extends State<LocationTestPage> {
  Position? _position;
  double? _distance;
  double? _accuracy;

  /// Replace with your office location11.544227802366102, 104.90738140002381
  final double officeLat = 11.544227802366102;
  final double officeLng = 104.90738140002381;

  final double allowedRadius = 50; // meters

  StreamSubscription<Position>? _stream;

  @override
  void initState() {
    super.initState();
    _startListening();
  }

  Future<void> _startListening() async {
    await Permission.location.request();

    LocationPermission permission = await Geolocator.requestPermission();

    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return;
    }

    _stream =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.best,
            distanceFilter: 2,
          ),
        ).listen((Position position) {
          double distance = Geolocator.distanceBetween(
            officeLat,
            officeLng,
            position.latitude,
            position.longitude,
          );

          setState(() {
            _position = position;
            _distance = distance;
            _accuracy = position.accuracy;
          });
        });
  }

  bool get insideOffice {
    if (_distance == null) return false;
    return _distance! <= allowedRadius;
  }

  @override
  void dispose() {
    _stream?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Office GPS Test")),
      body: Center(
        child: _position == null
            ? const Text("Waiting for location...")
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text("Latitude: ${_position!.latitude}"),
                  Text("Longitude: ${_position!.longitude}"),
                  const SizedBox(height: 10),

                  Text("Accuracy: ${_accuracy!.toStringAsFixed(2)} m"),

                  const SizedBox(height: 10),

                  Text(
                    "Distance from office: ${_distance!.toStringAsFixed(2)} m",
                    style: const TextStyle(fontSize: 18),
                  ),

                  const SizedBox(height: 20),

                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: insideOffice ? Colors.green : Colors.red,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      insideOffice ? "INSIDE OFFICE ✅" : "OUTSIDE OFFICE ❌",
                      style: const TextStyle(color: Colors.white, fontSize: 18),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
