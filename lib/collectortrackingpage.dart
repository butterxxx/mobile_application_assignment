import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CollectorTrackingPage extends StatefulWidget {
  final int pickupId;

  const CollectorTrackingPage({
    super.key,
    required this.pickupId,
  });

  @override
  State<CollectorTrackingPage> createState() => _CollectorTrackingPageState();
}

class _CollectorTrackingPageState extends State<CollectorTrackingPage> {
  final supabase = Supabase.instance.client;

  StreamSubscription<Position>? _positionSubscription;

  bool isTracking = false;
  bool isLoading = false;

  double? currentLatitude;
  double? currentLongitude;
  double? currentSpeed;
  double? currentHeading;

  @override
  void dispose() {
    _positionSubscription?.cancel();
    super.dispose();
  }

  Future<bool> _ensureLocationPermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enable location service')),
      );
      return false;
    }

    LocationPermission permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Location permission denied')),
      );
      return false;
    }

    if (permission == LocationPermission.deniedForever) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Location permission permanently denied'),
        ),
      );
      return false;
    }

    return true;
  }

  Future<void> _upsertCollectorLocation(Position position) async {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    await supabase.from('pickup_live_location').upsert(
      {
        'pickup_id': widget.pickupId,
        'collector_user_id': user.id,
        'latitude': position.latitude,
        'longitude': position.longitude,
        'heading': position.heading,
        'speed': position.speed,
        'updated_at': DateTime.now().toIso8601String(),
      },
      onConflict: 'pickup_id',
    );
  }

  Future<void> startTracking() async {
    final allowed = await _ensureLocationPermission();
    if (!allowed) return;

    setState(() {
      isLoading = true;
    });

    try {
      final user = supabase.auth.currentUser;
      if (user == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please login first')),
        );
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      setState(() {
        currentLatitude = position.latitude;
        currentLongitude = position.longitude;
        currentHeading = position.heading;
        currentSpeed = position.speed;
      });

      await _upsertCollectorLocation(position);

      await supabase
          .from('pickup')
          .update({'status': 'On The Way'})
          .eq('id', widget.pickupId);

      await _positionSubscription?.cancel();

      _positionSubscription = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 10,
        ),
      ).listen((Position position) async {
        setState(() {
          currentLatitude = position.latitude;
          currentLongitude = position.longitude;
          currentHeading = position.heading;
          currentSpeed = position.speed;
        });

        try {
          await _upsertCollectorLocation(position);
        } catch (e) {
          debugPrint('Failed to upload live location: $e');
        }
      });

      if (!mounted) return;
      setState(() {
        isTracking = true;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to start tracking: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() {
        isLoading = false;
      });
    }
  }

  Future<void> stopTracking() async {
    try {
      await _positionSubscription?.cancel();
      _positionSubscription = null;

      await supabase
          .from('pickup')
          .update({'status': 'Arrived'})
          .eq('id', widget.pickupId);

      if (!mounted) return;
      setState(() {
        isTracking = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tracking stopped')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to stop tracking: $e')),
      );
    }
  }

  String formatSpeed(double? speedInMeterPerSecond) {
    if (speedInMeterPerSecond == null) return '-';
    final kmh = speedInMeterPerSecond * 3.6;
    return '${kmh.toStringAsFixed(1)} km/h';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Collector Tracking'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pickup ID: ${widget.pickupId}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Latitude: ${currentLatitude?.toStringAsFixed(6) ?? '-'}',
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Longitude: ${currentLongitude?.toStringAsFixed(6) ?? '-'}',
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Heading: ${currentHeading?.toStringAsFixed(1) ?? '-'}',
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Speed: ${formatSpeed(currentSpeed)}',
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Status: ${isTracking ? 'Tracking...' : 'Stopped'}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: isTracking ? Colors.green : Colors.red,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: (isLoading || isTracking) ? null : startTracking,
                child: Text(isLoading ? 'Starting...' : 'Start Tracking'),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: OutlinedButton(
                onPressed: isTracking ? stopTracking : null,
                child: const Text('Stop Tracking'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}