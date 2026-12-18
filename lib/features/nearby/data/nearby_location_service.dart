import 'package:geolocator/geolocator.dart';

enum NearbyLocationStatus {
  granted,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  unavailable,
}

class NearbyCoordinates {
  const NearbyCoordinates({
    required this.latitude,
    required this.longitude,
  });

  final double latitude;
  final double longitude;
}

class NearbyLocationResult {
  const NearbyLocationResult(this.status, {this.coordinates});

  final NearbyLocationStatus status;
  final NearbyCoordinates? coordinates;
}

class NearbyLocationService {
  const NearbyLocationService();

  static double roundToPrivacyGrid(double value) =>
      (value * 100).roundToDouble() / 100;

  Future<NearbyLocationResult> requestApproximateLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const NearbyLocationResult(
          NearbyLocationStatus.serviceDisabled,
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        return const NearbyLocationResult(
          NearbyLocationStatus.permissionDenied,
        );
      }
      if (permission == LocationPermission.deniedForever) {
        return const NearbyLocationResult(
          NearbyLocationStatus.permissionDeniedForever,
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 12),
        ),
      );
      return NearbyLocationResult(
        NearbyLocationStatus.granted,
        coordinates: NearbyCoordinates(
          latitude: roundToPrivacyGrid(position.latitude),
          longitude: roundToPrivacyGrid(position.longitude),
        ),
      );
    } catch (_) {
      return const NearbyLocationResult(NearbyLocationStatus.unavailable);
    }
  }

  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();

  Future<bool> openAppSettings() => Geolocator.openAppSettings();
}
