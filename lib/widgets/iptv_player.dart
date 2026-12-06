import 'dart:async';

import 'package:flauncher/providers/epg_service.dart';
import 'package:flauncher/providers/iptv_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

/// Full-screen live player. DPad left/right switch channels, back exits.
class IptvPlayerScreen extends StatefulWidget {
  final List<IptvChannel> channels;
  final int initialIndex;

  const IptvPlayerScreen({
    super.key,
    required this.channels,
    required this.initialIndex,
  });

  @override
  State<IptvPlayerScreen> createState() => _IptvPlayerScreenState();
}

class _IptvPlayerScreenState extends State<IptvPlayerScreen> {
  late int _index;
  VideoPlayerController? _controller;
  bool _overlayVisible = true;
  bool _buffering = false;
  String? _error;
  Timer? _hideTimer;
  Timer? _retryTimer;
  Timer? _stallTimer;
  int _retries = 0;
  int _urlIndex = 0;
  Timer? _preRollTimer;
  int? _preRollRemaining;

  IptvChannel get channel => widget.channels[_index];

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    unawaited(EpgService.instance.load());
    _maybePreRollThen(() => _play());
  }

  /// Server-controlled pre-roll: AdPolicy is delivered via manifest.json.
  /// Disabled while the audience is small (owner flips the flag remotely).
  void _maybePreRollThen(VoidCallback play) {
    if (AdPolicy.shouldShowPreRoll()) {
      _showPreRoll(play);
    } else {
      play();
    }
  }

  void _showPreRoll(VoidCallback onDone) {
    int remaining = AdPolicy.preRollSeconds;
    setState(() {
      _error = null;
      _buffering = false;
      _preRollRemaining = remaining;
    });
    _preRollTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      remaining--;
      if (!mounted) return timer.cancel();
      if (remaining <= 0) {
        timer.cancel();
        setState(() => _preRollRemaining = null);
        onDone();
      } else {
        setState(() => _preRollRemaining = remaining);
      }
    });
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _retryTimer?.cancel();
    _stallTimer?.cancel();
    _preRollTimer?.cancel();
    _controller?.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<void> _play() async {
    _retryTimer?.cancel();
    _stallTimer?.cancel();
    setState(() {
      _buffering = true;
      _error = null;
    });
    final old = _controller;
    final url = channel.urls[_urlIndex.clamp(0, channel.urls.length - 1)];
    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    _controller = controller;
    await old?.dispose();
    if (!mounted) {
      await controller.dispose();
      return;
    }
    try {
      // Источник не ответил за 10 секунд — переключаемся на запасной.
      await controller.initialize().timeout(const Duration(seconds: 10));
      if (!mounted || _controller != controller) {
        await controller.dispose();
        return;
      }
      setState(() {});
      await controller.play();
      controller.addListener(() {
        if (!mounted) return;
        final buffering = controller.value.isBuffering && !controller.value.isPlaying && !controller.value.hasError;
        if (buffering != _buffering) setState(() => _buffering = buffering);
        if (controller.value.isPlaying) {
          _stallTimer?.cancel();
        }
        // Ошибка потока → пробуем запасной источник, потом повтор канала.
        if (controller.value.hasError && _retryTimer == null) {
          _handleStreamFailure();
        }
        if (controller.value.isCompleted && _retries < 5) {
          _scheduleRetry();
        }
      });
      _retries = 0;
      // Картина не пошла за 12 секунд (например, http-редирект на мусор) —
      // тоже считаем источник нерабочим.
      _stallTimer = Timer(const Duration(seconds: 12), () {
        if (!mounted) return;
        final value = _controller?.value;
        if (value == null) return;
        if (!value.isPlaying || value.isBuffering || value.hasError) {
          _handleStreamFailure();
        }
      });
    } catch (e) {
      _handleStreamFailure();
    }
  }

  /// У канала есть несколько источников (разные списки). Сначала перебираем
  /// их, затем пара полных повторов, и только потом показываем ошибку.
  void _handleStreamFailure() {
    if (!mounted) return;
    if (_urlIndex < channel.urls.length - 1) {
      _retryTimer?.cancel();
      _retryTimer = Timer(const Duration(milliseconds: 800), () {
        if (!mounted) return;
        _retryTimer = null;
        setState(() => _urlIndex++);
        _play();
      });
    } else if (_retries < 2) {
      _retries++;
      _urlIndex = 0;
      _scheduleRetry();
    } else {
      setState(() {
        _error = 'Поток недоступен';
        _buffering = false;
      });
    }
  }

  void _scheduleRetry() {
    _retries++;
    _retryTimer?.cancel();
    _retryTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) {
        _retryTimer = null;
        _play();
      }
    });
  }

  void _switchChannel(int delta) {
    final next = (_index + delta) % widget.channels.length;
    setState(() {
      _index = next < 0 ? next + widget.channels.length : next;
      _retries = 0;
      _urlIndex = 0;
    });
    _play();
    _showOverlay();
  }

  void _showOverlay() {
    setState(() => _overlayVisible = true);
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _overlayVisible = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
            return KeyEventResult.ignored;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
              event.logicalKey == LogicalKeyboardKey.select) {
            _switchChannel(-1);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
            _switchChannel(1);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowUp ||
              event.logicalKey == LogicalKeyboardKey.arrowDown ||
              event.logicalKey == LogicalKeyboardKey.enter ||
              event.logicalKey == LogicalKeyboardKey.gameButtonA) {
            _showOverlay();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: controller != null && controller.value.isInitialized
                  ? AspectRatio(
                      aspectRatio: controller.value.aspectRatio,
                      child: VideoPlayer(controller),
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (_buffering)
                          const CircularProgressIndicator(color: Colors.white),
                        if (_error != null)
                          Text(_error!,
                              style: const TextStyle(color: Colors.redAccent)),
                        if (_error == null && _buffering && _urlIndex > 0)
                          Text('Пробуем другой источник…',
                              style: TextStyle(
                                  color: Colors.white.withOpacity(0.6),
                                  fontSize: 14)),
                        const SizedBox(height: 8),
                        Text(
                          channel.name,
                          style: const TextStyle(color: Colors.white, fontSize: 20),
                        ),
                      ],
                    ),
            ),
            if (_preRollRemaining != null)
              Container(
                color: Colors.black,
                alignment: Alignment.center,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(loc.ads,
                        style: TextStyle(
                            color: Colors.white54,
                            fontSize: 14,
                            letterSpacing: 2)),
                    const SizedBox(height: 12),
                    Text('$_preRollRemaining',
                        style: const TextStyle(
                            color: Colors.white, fontSize: 48)),
                    const SizedBox(height: 24),
                    Text(channel.name,
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 16)),
                  ],
                ),
              ),
            if (_overlayVisible || _buffering || _error != null)
              Positioned(
                left: 24,
                bottom: 24,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 20, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              color: Colors.red,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            channel.name,
                            style: const TextStyle(
                                color: Colors.white, fontSize: 18),
                          ),
                          const SizedBox(width: 16),
                          Text(
                            loc.switchChannelsHint,
                            style: TextStyle(
                                color: Colors.white.withOpacity(0.6),
                                fontSize: 13),
                          ),
                        ],
                      ),
                      // Телепрограмма (Т-10): «сейчас в эфире» по tvg-id.
                      Builder(builder: (context) {
                        final epg = EpgService.instance
                            .programmeFor(channel.epgId, DateTime.now());
                        if (epg == null || epg.$1.isEmpty) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'Сейчас: ${epg.$1}${epg.$2 == null ? '' : '  •  далее: ${epg.$2}'}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: Colors.white.withOpacity(0.75),
                                fontSize: 13),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
