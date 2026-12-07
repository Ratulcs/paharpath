import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/video_model.dart';
import 'embedded_video_player.dart';

class VideoSection extends StatefulWidget {
  const VideoSection({
    super.key,
    this.placeId,
    this.district,
    this.compact = false,
  });

  final String? placeId;
  final String? district;
  final bool compact;

  @override
  State<VideoSection> createState() => _VideoSectionState();
}

class _VideoSectionState extends State<VideoSection> {
  String? _selectedVideoId;

  @override
  void didUpdateWidget(covariant VideoSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.placeId != widget.placeId ||
        oldWidget.district != widget.district) {
      _selectedVideoId = null;
    }
  }

  Query<Map<String, dynamic>> get _videosQuery {
    final videos = FirebaseFirestore.instance.collection('videos');
    if (widget.placeId != null) {
      return videos.where('placeId', isEqualTo: widget.placeId).limit(10);
    }
    final district = widget.district;
    if (district == null || district.trim().isEmpty) return videos.limit(10);
    return videos
        .where('district', isEqualTo: district.trim().toLowerCase())
        .limit(10);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _videosQuery.snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _messageCard('Could not load videos: ${snapshot.error}');
        }
        if (!snapshot.hasData) {
          return const Card(
            child: SizedBox(
              height: 68,
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        final videos = <VideoModel>[];
        try {
          for (final document in snapshot.data!.docs) {
            videos.add(VideoModel.fromSnapshot(document));
          }
        } on FormatException catch (error) {
          return _messageCard('Could not load videos: ${error.message}');
        }

        if (videos.isEmpty) return _messageCard('No videos available');
        VideoModel? selectedVideo;
        for (final video in videos) {
          if (video.id == _selectedVideoId) {
            selectedVideo = video;
            break;
          }
        }

        return Card(
          margin: EdgeInsets.symmetric(
            horizontal: widget.compact ? 12 : 8,
            vertical: 6,
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Videos',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 106,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: videos.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final video = videos[index];
                      final isSelected = video.id == _selectedVideoId;
                      return SizedBox(
                        width: 144,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => setState(
                            () =>
                                _selectedVideoId = isSelected ? null : video.id,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      _thumbnail(video.thumbnailUrl),
                                      const Center(
                                        child: Icon(
                                          Icons.play_circle_fill,
                                          color: Colors.white,
                                          size: 38,
                                        ),
                                      ),
                                      if (isSelected)
                                        const Align(
                                          alignment: Alignment.topRight,
                                          child: Icon(
                                            Icons.check_circle,
                                            color: Color(0xFF1B5E20),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                video.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                AnimatedSize(
                  duration: MediaQuery.of(context).disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: selectedVideo == null
                      ? const SizedBox(width: double.infinity, height: 0)
                      : Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: EmbeddedVideoPlayer(
                            key: ValueKey(selectedVideo.id),
                            url: selectedVideo.url,
                          ),
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _thumbnail(String? url) {
    if (url == null) {
      return Container(
        color: const Color(0xFF1F5E3B),
        child: const Center(
          child: Icon(Icons.ondemand_video, color: Colors.white, size: 32),
        ),
      );
    }
    return Image.network(
      url,
      fit: BoxFit.cover,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        final loaded = wasSynchronouslyLoaded || frame != null;
        return AnimatedOpacity(
          opacity: loaded ? 1 : 0,
          duration: MediaQuery.of(context).disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          child: child,
        );
      },
      errorBuilder: (context, error, stackTrace) => Container(
        color: const Color(0xFF1F5E3B),
        child: const Center(
          child: Icon(Icons.ondemand_video, color: Colors.white, size: 32),
        ),
      ),
    );
  }

  Widget _messageCard(String message) {
    return Card(
      margin: EdgeInsets.symmetric(
        horizontal: widget.compact ? 12 : 8,
        vertical: 6,
      ),
      child: Padding(padding: const EdgeInsets.all(16), child: Text(message)),
    );
  }
}
