import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/place_model.dart';

class PlaceService {
  static const String baseUrl = String.fromEnvironment(
    'PAHARPATH_API_URL',
    defaultValue: 'http://localhost:5000',
  );
  static const int _pageSize = 100;

  Future<List<PlaceModel>> fetchAllPlaces() async {
    final places = <PlaceModel>[];
    var page = 1;
    var totalPages = 1;

    do {
      final uri = Uri.parse('$baseUrl/api/places')
          .replace(queryParameters: {'page': '$page', 'limit': '$_pageSize'});
      final response = await http.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw HttpException('Server error (${response.statusCode})', uri: uri);
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> || decoded['data'] is! List) {
        throw const FormatException(
          'The places response has an invalid shape.',
        );
      }

      final data = decoded['data'] as List;
      for (final item in data) {
        if (item is! Map<String, dynamic>) {
          throw const FormatException('A place in the response is invalid.');
        }
        places.add(PlaceModel.fromJson(item));
      }

      final pages = decoded['totalPages'];
      if (pages is int && pages > 0) totalPages = pages;
      page++;
    } while (page <= totalPages);

    return places;
  }
}
