import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

/// Раздел «Камеры» (Т-08): добавление RTSP-камер видеонаблюдения и живой
/// просмотр. RTSP поддержан плеером (media3-exoplayer-rtsp).
/// Типовой адрес камеры: rtsp://логин:пароль@ip-камеры:554/stream1
class CamerasScreen extends StatefulWidget {
  const CamerasScreen({super.key});

  @override
  State<CamerasScreen> createState() => _CamerasScreenState();
}

class _Camera {
  final String name;
  final String url;

  const _Camera(this.name, this.url);

  Map<String, dynamic> toJson() => {'name': name, 'url': url};

  static _Camera fromJson(Map<String, dynamic> json) =>
      _Camera(json['name'] as String? ?? 'Камера', json['url'] as String);
}

class _CamerasScreenState extends State<CamerasScreen> {
  List<_Camera> _cameras = [];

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
            .map((e) => _Camera.fromJson(e as Map<String, dynamic>))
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
    final nameController = TextEditingController();
    final urlController = TextEditingController(text: 'rtsp://');
    final added = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Добавить камеру',
            style: TextStyle(color: Colors.white)),
        backgroundColor: const Color(0xFF0B2340),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              autofocus: true,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Название',
                labelStyle: TextStyle(color: Colors.white70),
                enabledBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: Colors.white24)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: urlController,
              keyboardType: TextInputType.url,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'RTSP-адрес камеры',
                labelStyle: TextStyle(color: Colors.white70),
                helperText:
                    'rtsp://логин:пароль@ip-камеры:554/stream1 — есть у Hikvision, Dahua, TP-Link, Xiaomi',
                helperStyle: TextStyle(color: Colors.white38, fontSize: 11),
                enabledBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: Colors.white24)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Отмена')),
          TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Добавить')),
        ],
      ),
    );
    if (added == true) {
      final url = urlController.text.trim();
      if (url.startsWith('rtsp://') && url.length > 7) {
        setState(() {
          _cameras.add(_Camera(
            nameController.text.trim().isEmpty
                ? 'Камера ${_cameras.length + 1}'
                : nameController.text.trim(),
            url,
          ));
        });
        await _save();
      }
    }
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
                'Подключаются по RTSP-адресу — он есть у большинства IP-камер '
                '(Hikvision, Dahua, TP-Link, Xiaomi и др.). Адрес смотрите в '
                'приложении/инструкции камеры.',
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
                                camera.url,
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
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Полноэкранный просмотр камеры. Клавиша «Назад» — выход.
class CameraPlayerScreen extends StatefulWidget {
  final _Camera camera;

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
