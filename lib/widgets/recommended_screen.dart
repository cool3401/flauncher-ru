import 'dart:convert';
import 'dart:io';

import 'package:flauncher/providers/iptv_service.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

class RecommendedApp {
  final String name;
  final String subtitle;
  final IconData icon;
  final String kind; // 'apk' — download & install, 'store' — open store page
  final String githubRepo; // for kind=apk
  final String? storeUrl; // for kind=store

  const RecommendedApp({
    required this.name,
    required this.subtitle,
    required this.icon,
    required this.kind,
    this.githubRepo = '',
    this.storeUrl,
  });
}

const kRecommendedApps = <RecommendedApp>[
  RecommendedApp(
    name: 'SmartTube',
    subtitle: 'YouTube без рекламы',
    icon: Icons.ondemand_video,
    kind: 'apk',
    githubRepo: 'yuliskov/SmartTube',
  ),
  RecommendedApp(
    name: 'v2rayNG',
    subtitle: 'VPN-клиент (VLESS, Hysteria2)',
    icon: Icons.shield_outlined,
    kind: 'apk',
    githubRepo: '2dust/v2rayNG',
  ),
  RecommendedApp(
    name: 'ivi',
    subtitle: 'Фильмы и сериалы — из RuStore',
    icon: Icons.movie_outlined,
    kind: 'store',
    storeUrl: 'https://www.rustore.ru/catalog/app/ru.ivi.client',
  ),
  RecommendedApp(
    name: 'Кинопоиск',
    subtitle: 'Кино — из RuStore',
    icon: Icons.local_movies_outlined,
    kind: 'store',
    storeUrl: 'https://www.rustore.ru/catalog/app/ru.kinopoisk',
  ),
];

/// Recommended apps screen: one-tap install from OFFICIAL sources only.
/// SmartTube/v2rayNG come from their own GitHub releases; ivi/Kinopoisk
/// open their official RuStore pages. No third-party APK repacks.
class RecommendedScreen extends StatefulWidget {
  const RecommendedScreen({super.key});

  @override
  State<RecommendedScreen> createState() => _RecommendedScreenState();
}

enum _InstallState { idle, resolving, downloading, installing, done, failed }

class _RecommendedScreenState extends State<RecommendedScreen> {
  final Map<String, _InstallState> _states = {};
  final Map<String, double> _progress = {};

  Future<String> _resolveLatestApkUrl(RecommendedApp app) async {
    // Preferred: owner's mirror serves the APK (client never hits GitHub).
    final manifest = await fetchMirrorManifest();
    if (manifest != null && kMirrorBaseUrl != null) {
      final apps = manifest['apps'] as Map<String, dynamic>?;
      final entry = apps?[app.name] as Map<String, dynamic>?;
      final apk = entry?['apk'] as String?;
      if (apk != null && apk.isNotEmpty) {
        return apk.startsWith('http') ? apk : '$kMirrorBaseUrl$apk';
      }
    }
    // Fallback: resolve the latest official GitHub release.
    final response = await http
        .get(Uri.parse('https://api.github.com/repos/${app.githubRepo}/releases/latest'))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw Exception('GitHub HTTP ${response.statusCode}');
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
    final assets = (data['assets'] as List?) ?? const [];
    for (final asset in assets) {
      final name = (asset['name'] as String?) ?? '';
      final url = (asset['browser_download_url'] as String?) ?? '';
      if (url.endsWith('.apk') &&
          (name.contains('armeabi-v7a') || name.contains('armv7'))) {
        return url;
      }
    }
    for (final asset in assets) {
      final url = (asset['browser_download_url'] as String?) ?? '';
      if (url.endsWith('.apk')) return url;
    }
    throw Exception('APK не найден в релизе');
  }

  Future<void> _install(RecommendedApp app) async {
    final key = app.name;
    setState(() => _states[key] = _InstallState.resolving);
    try {
      if (app.kind == 'store' && app.storeUrl != null) {
        setState(() => _states[key] = _InstallState.installing);
        // RuStore intercepts https links to its catalog pages on devices
        // where RuStore is installed; otherwise the web page opens.
        await OpenFilex.open(app.storeUrl!);
        setState(() => _states[key] = _InstallState.done);
        return;
      }

      final url = await _resolveLatestApkUrl(app);
      setState(() {
        _states[key] = _InstallState.downloading;
        _progress[key] = 0;
      });
      final request = http.Request('GET', Uri.parse(url));
      final response = await http.Client().send(request);
      final total = response.contentLength ?? 0;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/${app.name}_latest.apk');
      final sink = file.openWrite();
      var received = 0;
      await for (final chunk in response.stream) {
        received += chunk.length;
        sink.add(chunk);
        if (total > 0 && (received % (256 * 1024)) < chunk.length) {
          setState(() => _progress[key] = received / total);
        }
      }
      await sink.flush();
      await sink.close();
      setState(() => _states[key] = _InstallState.installing);
      final result = await OpenFilex.open(file.path, type: 'application/vnd.android.package-archive');
      setState(() {
        _states[key] = result.type.toString().contains('done')
            ? _InstallState.done
            : _InstallState.failed;
      });
    } catch (e) {
      setState(() => _states[key] = _InstallState.failed);
    }
  }

  String _label(_InstallState? state, double progress) {
    switch (state) {
      case _InstallState.resolving:
        return 'Ищу последний релиз…';
      case _InstallState.downloading:
        return progress > 0
            ? 'Скачиваю… ${(progress * 100).toStringAsFixed(0)}%'
            : 'Скачиваю…';
      case _InstallState.installing:
        return 'Открыл установщик — подтверди установку';
      case _InstallState.done:
        return 'Готово';
      case _InstallState.failed:
        return 'Ошибка — нажми, чтобы повторить';
      default:
        return 'Установить';
    }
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
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Рекомендуем',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: Text(
                'Установка в один тап из официальных источников: SmartTube и v2rayNG — с GitHub разработчиков, ivi и Кинопоиск — страница в RuStore.',
                style: TextStyle(
                    color: Colors.white.withOpacity(0.6), fontSize: 13),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                children: [
                  for (final app in kRecommendedApps)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _appCard(app),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _appCard(RecommendedApp app) {
    final state = _states[app.name];
    final progress = _progress[app.name] ?? 0;
    final busy = state == _InstallState.resolving ||
        state == _InstallState.downloading ||
        state == _InstallState.installing;
    return InkWell(
      onTap: busy ? null : () => _install(app),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: state == _InstallState.failed
                ? Colors.redAccent
                : Colors.white.withOpacity(0.1),
          ),
        ),
        child: Row(
          children: [
            Icon(app.icon, color: const Color(0xFF36A0FA), size: 40),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(app.name,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(app.subtitle,
                      style: TextStyle(
                          color: Colors.white.withOpacity(0.6), fontSize: 13)),
                  if (state == _InstallState.downloading && progress > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: LinearProgressIndicator(
                        value: progress,
                        color: const Color(0xFF36A0FA),
                        backgroundColor: Colors.white12,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            busy
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : Text(
                    _label(state, progress),
                    style: TextStyle(
                        color: state == _InstallState.failed
                            ? Colors.redAccent
                            : Colors.white70,
                        fontSize: 14),
                  ),
          ],
        ),
      ),
    );
  }
}
