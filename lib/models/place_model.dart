import 'package:latlong2/latlong.dart';

class PlaceModel {
  const PlaceModel({
    required this.name,
    required this.district,
    required this.category,
    required this.entryFee,
    required this.latitude,
    required this.longitude,
  });

  final String name;
  final String district;
  final String category;
  final num? entryFee;
  final double? latitude;
  final double? longitude;

  LatLng? get location {
    final lat = latitude;
    final lon = longitude;
    if (lat == null || lon == null || !lat.isFinite || !lon.isFinite) {
      return null;
    }
    if (lat < -90 || lat > 90 || lon < -180 || lon > 180) return null;
    return LatLng(lat, lon);
  }

  factory PlaceModel.fromJson(Map<String, dynamic> json) {
    String requiredString(String key) {
      final value = json[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
      throw FormatException('Place is missing a valid "$key" field.');
    }

    double? coordinate(String key) {
      final value = json[key];
      if (value is num) return value.toDouble();
      if (value is String) return double.tryParse(value);
      return null;
    }

    final fee = json['entryFee'];
    return PlaceModel(
      name: requiredString('name'),
      district: requiredString('district'),
      category: (json['category'] ?? json['type'] ?? 'Place').toString(),
      entryFee: fee is num ? fee : num.tryParse('$fee'),
      latitude: coordinate('latitude'),
      longitude: coordinate('longitude'),
    );
  }
}
