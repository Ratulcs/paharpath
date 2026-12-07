import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

class VideoModel {
  const VideoModel({
    required this.id,
    required this.title,
    required this.url,
    required this.placeId,
    required this.district,
    required this.category,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String url;
  final String placeId;
  final String district;
  final String category;
  final DateTime? createdAt;

  String? get thumbnailUrl {
    final normalizedUrl = url.trim().replaceFirst(RegExp(r'^http:'), 'https:');
    final videoId = YoutubePlayerController.convertUrlToId(normalizedUrl);
    if (videoId == null) return null;
    return 'https://img.youtube.com/vi/$videoId/hqdefault.jpg';
  }

  factory VideoModel.fromSnapshot(
    QueryDocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data();

    String requiredString(String key) {
      final value = data[key];
      if (value is String && value.isNotEmpty) return value;
      throw FormatException('Video is missing a valid "$key" field.');
    }

    final createdAtValue = data['createdAt'];
    final DateTime? createdAt;
    if (createdAtValue == null) {
      createdAt = null;
    } else if (createdAtValue is Timestamp) {
      createdAt = createdAtValue.toDate();
    } else {
      throw const FormatException('Video has an invalid "createdAt" field.');
    }

    return VideoModel(
      id: snapshot.id,
      title: requiredString('title'),
      url: requiredString('url'),
      placeId: requiredString('placeId'),
      district: requiredString('district'),
      category: requiredString('category'),
      createdAt: createdAt,
    );
  }
}
