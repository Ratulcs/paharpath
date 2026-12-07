import 'package:flutter_test/flutter_test.dart';
import 'package:paharpath/models/place_model.dart';

void main() {
  group('PlaceModel.fromJson', () {
    test('parses numeric coordinates and entry fee', () {
      final place = PlaceModel.fromJson({
        'name': 'Nilgiri',
        'district': 'Bandarban',
        'category': 'Hill',
        'entryFee': 50,
        'latitude': 21.7833,
        'longitude': 92.35,
      });

      expect(place.location?.latitude, 21.7833);
      expect(place.location?.longitude, 92.35);
      expect(place.entryFee, 50);
    });

    test('leaves places without usable coordinates unmappable', () {
      final place = PlaceModel.fromJson({
        'name': 'Unknown place',
        'district': 'Bandarban',
        'category': 'Hill',
        'latitude': 'not-a-coordinate',
      });

      expect(place.location, isNull);
    });
  });
}
