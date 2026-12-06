import 'dart:io';

import 'package:flauncher/flauncher_channel.dart';
import 'package:flauncher/providers/apps_service.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

/// Экран «Оптимизация» (Т-09): место на диске, очистка кэша лаунчера,
/// список приложений с переходом к системной странице «О приложении»
/// (кэш чужих приложений на Android TV без root автоматически не чистится).
class OptimizerScreen extends StatefulWidget {
  const OptimizerScreen({super.key});

  @override
  State<OptimizerScreen> createState() => _OptimizerScreenState();
}

class _OptimizerScreenState extends State<OptimizerScreen> {
  final FLauncherChannel _channel = FLauncherChannel();

  String _gb(num bytes) => '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(1)} ГБ';

  Future<void> _clearLauncherCache() async {
    final dir = await getTemporaryDirectory();
    var freed = 0;
    if (await dir.exists()) {
      await for (final entity in dir.list()) {
        try {
          if (entity is File) {
            freed += await entity.length();
            await entity.delete();
          } else if (entity is Directory) {
            await entity.delete(recursive: true);
          }
        } catch (_) {}
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 3),
      content: Text('Освобождено ${_gb(freed)} кэша Дома TV',
          style: const TextStyle(color: Colors.white)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final appsService = context.read<AppsService>();
    final apps = appsService.applications
        .where((app) => app.packageName != 'ru.domatv.launcher')
        .toList();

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
                  const Text('Оптимизация',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            // Хранилище
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
              child: FutureBuilder<Map<String, num>>(
                future: _channel.getStorageInfo(),
                builder: (context, snapshot) {
                  final data = snapshot.data;
                  if (data == null || (data['total'] ?? 0) == 0) {
                    return const SizedBox.shrink();
                  }
                  final total = data['total']!;
                  final free = data['free']!;
                  final used = (total - free) / total;
                  return Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.45),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Хранилище: свободно ${_gb(free)} из ${_gb(total)}',
                            style: const TextStyle(
                                color: Colors.white, fontSize: 18)),
                        const SizedBox(height: 12),
                        LinearProgressIndicator(
                          value: used.clamp(0.0, 1.0),
                          backgroundColor: Colors.white12,
                          color: used > 0.9 ? Colors.redAccent : const Color(0xFF36A0FA),
                          minHeight: 10,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: Row(
                children: [
                  ElevatedButton.icon(
                    onPressed: _clearLauncherCache,
                    icon: const Icon(Icons.auto_fix_high),
                    label: const Text('Очистить кэш Дома TV'),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 12, 24, 4),
              child: Text(
                'Приложения. Автоочистка кэша чужих приложений на Android TV '
                'без root невозможна — открой «Инфо», там можно очистить вручную.',
                style: TextStyle(color: Colors.white38, fontSize: 12),
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(24),
                itemCount: apps.length,
                itemBuilder: (context, index) {
                  final app = apps[index];
                  return Card(
                    color: Colors.black.withOpacity(0.35),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: const BorderSide(color: Colors.white12),
                    ),
                    child: ListTile(
                      title: Text(app.name,
                          style:
                              const TextStyle(color: Colors.white, fontSize: 16)),
                      subtitle: app.sideloaded
                          ? const Text('установлено вручную (APK)',
                              style: TextStyle(color: Color(0xFFFFD54F), fontSize: 12))
                          : null,
                      trailing: TextButton(
                        onPressed: () => appsService.openAppInfo(app),
                        child: const Text('Инфо'),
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
