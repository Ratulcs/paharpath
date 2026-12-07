import 'package:firebase_auth/firebase_auth.dart';
import 'package:graphql_flutter/graphql_flutter.dart';

import 'place_service.dart';

class GraphQLService {
  GraphQLService._();

  static final GraphQLClient _client = GraphQLClient(
    link: AuthLink(
      getToken: () async {
        final token = await FirebaseAuth.instance.currentUser?.getIdToken();
        return token == null ? null : 'Bearer $token';
      },
    ).concat(HttpLink('${PlaceService.baseUrl}/graphql')),
    cache: GraphQLCache(store: InMemoryStore()),
  );

  static Future<Map<String, dynamic>> fetchCategory({
    required String category,
    required int page,
    required String? district,
    int limit = 5,
  }) async {
    const categories = {
      'places',
      'waterfalls',
      'foods',
      'restaurants',
      'hotels',
      'vehicles',
    };
    if (!categories.contains(category)) {
      throw ArgumentError.value(category, 'category', 'Unknown data category');
    }

    final placesQuery = category == 'places';
    final typeDeclaration = placesQuery ? ', \$type: String' : '';
    final typeArgument = placesQuery ? ', type: \$type' : '';
    final query = gql('''
      query FetchCategory(
        \$district: String,
        \$page: Int!,
        \$limit: Int!$typeDeclaration
      ) {
        $category(district: \$district, page: \$page, limit: \$limit$typeArgument) {
          items {
            id
            name
            district
            upazila
            type
            category
            entryFee
            latitude
            longitude
            price
          }
          totalPages
          currentPage
        }
      }
    ''');
    final variables = <String, dynamic>{
      'district': district,
      'page': page,
      'limit': limit,
      if (placesQuery) 'type': null,
    };
    final result = await _client.query(
      QueryOptions(document: query, variables: variables),
    );
    if (result.hasException) {
      throw Exception('GraphQL request failed: ${result.exception}');
    }

    final connection = result.data?[category];
    if (connection is! Map<String, dynamic> ||
        connection['items'] is! List ||
        connection['totalPages'] is! int ||
        connection['currentPage'] is! int) {
      throw const FormatException('The GraphQL places response is invalid.');
    }

    final items = <Map<String, dynamic>>[];
    for (final item in connection['items'] as List) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('A GraphQL place is invalid.');
      }
      final normalizedItem = {
        ...item,
        'category': item['category'] ?? item['type'],
      };
      normalizedItem.remove('id');
      items.add(normalizedItem);
    }

    return {
      'data': items,
      'totalPages': connection['totalPages'],
      'page': connection['currentPage'],
    };
  }
}
