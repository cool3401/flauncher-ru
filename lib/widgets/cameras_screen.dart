import 'dart:async';
import 'dart:convert';

import 'package:flauncher/models/rtsp_camera.dart';
import 'package:flauncher/widgets/camera_setup.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

/// Раздел «Камеры» (Т-08): IP-камеры и видеорегистраторы с RTSP-потоком и
/// живой просмотр. Адрес собирает мастер «Добавить камеру» (camera_setup.dart),
/// подсказка — экран «Как подключить?».
class CamerasScreen extends StatefulWidget {
  const CamerasScreen({super.key});

  @override
  State<CamerasScreen> createState() => _CamerasScreenState();
}

class _CamerasScreenState extends State<CamerasScreen> {
  List<RtspCamera> _cameras = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('rtsp_cameras');
    if (raw != null) {
      try {
        final list = (jsonDecode(raw) as List)
            .map((e) => RtspCamera.fromJson(e as Map<String, dynamic>))
            .toList();
        if (mounted) setState(() => _cameras = list);
        return;
      } catch (_) {}
    }
    if (mounted) setState(() => _cameras = []);
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'rtsp_cameras', jsonEncode(_cameras.map((c) => c.toJson()).toList()));
  }

  Future<void> _addCamera() async {
    final camera = await Navigator.of(context).push<RtspCamera>(
      MaterialPageRoute(builder: (_) => AddCameraScreen(number: _cameras.length + 1)),
    );
    if (camera == null) return;
    setState(() => _cameras.add(camera));
    await _save();
  }

  void _openHelp() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const CameraHelpScreen()),
    );
  }

  Future<void> _removeCamera(int index) async {
    setState(() => _cameras.removeAt(index));
    await _save();
  }

  void _openCamera(int index) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => CameraPlayerScreen(camera: _cameras[index]),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF011526),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                  ),
                  const SizedBox(width: 8),
                  const Text('Камеры',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.bold)),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _openHelp,
                    icon: const Icon(Icons.help_outline, color: Colors.white),
                    label: const Text('Как подключить?',
                        style: TextStyle(color: Colors.white)),
                  ),
                  TextButton.icon(
                    onPressed: _addCamera,
                    icon: const Icon(Icons.add, color: Colors.white),
                    label: const Text('Добавить',
                        style: TextStyle(color: Colors.white)),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 4, 24, 12),
              child: Text(
                'IP-камеры и видеорегистраторы, которые отдают видео по RTSP. '
                'Не знаете адрес камеры — нажмите «Как подключить?».',
                style: TextStyle(color: Colors.white54, fontSize: 13),
              ),
            ),
            Expanded(
              child: _cameras.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.videocam_outlined,
                              color: Colors.white38, size: 72),
                          const SizedBox(height: 16),
                          const Text('Камер пока нет',
                              style: TextStyle(color: Colors.white70, fontSize: 18)),
                          const SizedBox(height: 20),
                          ElevatedButton.icon(
                            onPressed: _addCamera,
                            icon: const Icon(Icons.add),
                            label: const Text('Добавить камеру'),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: _openHelp,
                            icon: const Icon(Icons.help_outline),
                            label: const Text('Как подключить камеру?'),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      itemCount: _cameras.length,
                      itemBuilder: (context, index) {
                        final camera = _cameras[index];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Focus(
                            // Список строит строки лениво: без прокрутки к
                            // сфокусированной строке пульт не дойдёт до хвоста.
                            canRequestFocus: false,
                            skipTraversal: true,
                            onFocusChange: (focused) {
                              if (focused) _reveal(context);
                            },
                            child: Card(
                            color: Colors.black.withOpacity(0.45),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: const BorderSide(color: Colors.white24),
                            ),
                            child: ListTile(
                              autofocus: index == 0,
                              leading: const Icon(Icons.videocam,
                                  color: Color(0xFF7FC4FF), size: 36),
                              title: Text(camera.name,
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 18)),
                              subtitle: Text(
                                camera.maskedUrl,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white38, fontSize: 12),
                              ),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline,
                                    color: Colors.white38),
                                onPressed: () => _removeCamera(index),
                              ),
                              onTap: () => _openCamera(index),
                            ),
                          ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _reveal(BuildContext context) {
    Scrollable.ensureVisible(context,
        alignment: 0.5, curve: Curves.easeInOut, duration: const Duration(milliseconds: 100));
  }
}

/// Полноэкранный просмотр камеры. Клавиша «Назад» — выход.
class CameraPlayerScreen extends StatefulWidget {
  final RtspCamera camera;

  const CameraPlayerScreen({super.key, required this.camera});

  @override
  State<CameraPlayerScreen> createState() => _CameraPlayerScreenState();
}

class _CameraPlayerScreenState extends State<CameraPlayerScreen> {
  VideoPlayerController? _controller;
  bool _buffering = true;
  String? _error;
  int _attempts = 0;
  Timer? _retryTimer;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _play();
  }

  Future<void> _play() async {
    setState(() {
      _buffering = true;
      _error = null;
    });
    final old = _controller;
    final controller =
        VideoPlayerController.networkUrl(Uri.parse(widget.camera.url));
    _controller = controller;
    await old?.dispose();
    if (!mounted) {
      await controller.dispose();
      return;
    }
    try {
      await controller.initialize();
      if (!mounted || _controller != controller) {
        await controller.dispose();
        return;
      }
      setState(() => _buffering = false);
      await controller.play();
      controller.addListener(() {
        if (!mounted) return;
        if (controller.value.hasError) {
          if (_attempts < 2) {
            _attempts++;
            _scheduleRetry();
          } else if (!_buffering) {
            setState(() {
              _error = 'Камера недоступна';
              _buffering = false;
            });
          }
        }
      });
    } catch (_) {
      if (_attempts < 2) {
        _attempts++;
        _scheduleRetry();
      } else {
        if (mounted) {
          setState(() {
            _error = 'Камера недоступна';
            _buffering = false;
          });
        }
      }
    }
  }

  void _scheduleRetry() {
    _retryTimer?.cancel();
    _retryTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) _play();
    });
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _controller?.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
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
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(_error!,
                              style: const TextStyle(color: Colors.redAccent)),
                        ),
                      const SizedBox(height: 8),
                      Text(widget.camera.name,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 20)),
                    ],
                  ),
          ),
          Positioned(
            left: 24,
            bottom: 24,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.6),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                        color: Colors.red, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 10),
                  Text(widget.camera.name,
                      style: const TextStyle(color: Colors.white)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
