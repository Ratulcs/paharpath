import 'dart:async';

import 'package:chewie/chewie.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

final RouteObserver<ModalRoute<dynamic>> videoRouteObserver =
    RouteObserver<ModalRoute<dynamic>>();

class EmbeddedVideoPlayer extends StatefulWidget {
  const EmbeddedVideoPlayer({super.key, required this.url});

  final String url;

  @override
  State<EmbeddedVideoPlayer> createState() => _EmbeddedVideoPlayerState();
}

class _EmbeddedVideoPlayerState extends State<EmbeddedVideoPlayer>
    with WidgetsBindingObserver, RouteAware {
  YoutubePlayerController? _youtubeController;
  StreamSubscription<YoutubePlayerValue>? _youtubeSubscription;
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  ModalRoute<dynamic>? _route;
  String? _error;
  bool _loading = true;
  bool _youtubeReady = false;
  bool _youtubeFullscreen = false;
  bool _isMuted = false;
  int _loadVersion = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadVideo());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == _route) return;
    if (_route != null) videoRouteObserver.unsubscribe(this);
    _route = route;
    if (route != null) videoRouteObserver.subscribe(this, route);
  }

  @override
  void didUpdateWidget(covariant EmbeddedVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) unawaited(_loadVideo());
  }

  @override
  void didPushNext() {
    if (_chewieController?.isFullScreen == true) return;
    if (_youtubeFullscreen) _youtubeController?.exitFullScreen();
    unawaited(_pause());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      unawaited(_pause());
    }
  }

  Future<void> _loadVideo() async {
    final loadVersion = ++_loadVersion;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
        _youtubeReady = false;
        _youtubeFullscreen = false;
        _isMuted = false;
      });
    }

    await _disposeControllers();
    if (!mounted || loadVersion != _loadVersion) return;

    final uri = Uri.tryParse(widget.url.trim());
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      _setError('This video URL is invalid.');
      return;
    }

    final host = uri.host.toLowerCase();
    final isYoutube =
        host == 'youtube.com' ||
        host.endsWith('.youtube.com') ||
        host == 'youtube-nocookie.com' ||
        host.endsWith('.youtube-nocookie.com') ||
        host == 'youtu.be';
    final youtubeUrl = uri.scheme == 'http'
        ? widget.url.trim().replaceFirst('http:', 'https:')
        : widget.url.trim();

    if (isYoutube) {
      final videoId = YoutubePlayerController.convertUrlToId(youtubeUrl);
      if (videoId == null) {
        _setError('This YouTube URL is invalid.');
        return;
      }

      final controller = YoutubePlayerController.fromVideoId(videoId: videoId);
      _youtubeController = controller;
      _youtubeSubscription = controller.listen(_onYoutubeValue);
      if (mounted) setState(() => _loading = false);
      return;
    }

    if (!uri.path.toLowerCase().endsWith('.mp4')) {
      _setError('Only YouTube links and direct .mp4 URLs are supported.');
      return;
    }

    try {
      final videoController = VideoPlayerController.networkUrl(uri);
      _videoController = videoController;
      await videoController.initialize();
      if (!mounted || loadVersion != _loadVersion) return;

      _chewieController = ChewieController(
        videoPlayerController: videoController,
        autoPlay: false,
        allowFullScreen: true,
        allowMuting: true,
        fullScreenByDefault: false,
        deviceOrientationsOnEnterFullScreen: const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ],
        deviceOrientationsAfterFullScreen: const [DeviceOrientation.portraitUp],
      );
      setState(() => _loading = false);
    } catch (error) {
      debugPrint('VIDEO INITIALIZATION ERROR: $error');
      _setError('Could not load this video.');
    }
  }

  void _onYoutubeValue(YoutubePlayerValue value) {
    if (value.fullScreenOption.enabled != _youtubeFullscreen) {
      _youtubeFullscreen = value.fullScreenOption.enabled;
      if (!kIsWeb) {
        unawaited(
          SystemChrome.setPreferredOrientations(
            _youtubeFullscreen
                ? const [
                    DeviceOrientation.landscapeLeft,
                    DeviceOrientation.landscapeRight,
                  ]
                : const [DeviceOrientation.portraitUp],
          ),
        );
      }
    }

    if (value.hasError) {
      _setError('YouTube could not play this video (${value.error}).');
    } else if (!_youtubeReady && value.playerState != PlayerState.unknown) {
      if (mounted) setState(() => _youtubeReady = true);
    }
  }

  void _setError(String message) {
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = message;
    });
  }

  Future<void> _toggleMute() async {
    final controller = _youtubeController;
    if (controller == null) return;

    try {
      final isMuted = await controller.isMuted;
      if (isMuted) {
        await controller.unMute();
      } else {
        await controller.mute();
      }
      if (mounted) setState(() => _isMuted = !isMuted);
    } catch (error) {
      debugPrint('VIDEO MUTE ERROR: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not change video audio: $error')),
        );
      }
    }
  }

  Future<void> _pause() async {
    final youtubeController = _youtubeController;
    final videoController = _videoController;
    try {
      if (youtubeController != null) {
        await youtubeController.pauseVideo();
      }
      if (videoController != null &&
          videoController.value.isInitialized &&
          videoController.value.isPlaying) {
        await videoController.pause();
      }
    } catch (error) {
      debugPrint('VIDEO PAUSE ERROR: $error');
    }
  }

  Future<void> _disposeControllers() async {
    await _youtubeSubscription?.cancel();
    _youtubeSubscription = null;

    final chewieController = _chewieController;
    _chewieController = null;
    chewieController?.dispose();

    final videoController = _videoController;
    _videoController = null;
    if (videoController != null) await videoController.dispose();

    final youtubeController = _youtubeController;
    _youtubeController = null;
    if (youtubeController != null) await youtubeController.close();
  }

  @override
  void dispose() {
    _loadVersion++;
    WidgetsBinding.instance.removeObserver(this);
    videoRouteObserver.unsubscribe(this);
    if (_youtubeFullscreen && !kIsWeb) {
      unawaited(
        SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.portraitUp,
        ]),
      );
    }
    unawaited(_disposeControllers());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const AspectRatio(
        aspectRatio: 16 / 9,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(_error!, textAlign: TextAlign.center),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => unawaited(_loadVideo()),
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final youtubeController = _youtubeController;
    if (youtubeController != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                YoutubePlayer(controller: youtubeController),
                if (!_youtubeReady)
                  const IgnorePointer(
                    child: Center(child: CircularProgressIndicator()),
                  ),
              ],
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: IconButton(
              tooltip: _isMuted ? 'Unmute' : 'Mute',
              onPressed: _toggleMute,
              icon: Icon(_isMuted ? Icons.volume_off : Icons.volume_up),
            ),
          ),
        ],
      );
    }

    final chewieController = _chewieController;
    if (chewieController != null) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: Chewie(controller: chewieController),
      );
    }

    return const SizedBox.shrink();
  }
}
