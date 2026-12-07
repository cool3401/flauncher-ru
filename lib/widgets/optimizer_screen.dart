import 'dart:async';
import 'dart:io';

import 'package:flauncher/flauncher_channel.dart';
import 'package:flauncher/models/app.dart';
import 'package:flauncher/providers/apps_service.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

/// Экран «Оптимизация» (Т-09, переработан в Т-17): единый список — что можно
/// освободить и приложения по размеру установки.
/// Без root лаунчер чистит только свой кэш; кэш и данные чужих приложений
/// чистит система на странице «О приложении» — туда ведёт «Инфо».
class OptimizerScreen extends StatefulWidget {
  const OptimizerScreen({super.key});

  @override
  State<OptimizerScreen> createState() => _OptimizerScreenState();
}

class _OptimizerScreenState extends State<OptimizerScreen> {
  final FLauncherChannel _channel = FLauncherChannel();

  Map<String, num>? _storage;
  bool _storageLoaded = false;
  int _cacheBytes = 0;
  bool _cacheLoaded = false;
  Map<String, num> _appSizes = {};
  bool _sizesLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadStorage();
    _loadCache();
    _loadAppSizes();
  }

  /// Три части грузятся независимо: медленный или неудавшийся подсчёт кэша
  /// не держит в «…» полосу хранилища и список приложений.
  void _update(void Function() change) {
    if (mounted) setState(change);
  }

  Future<void> _loadStorage() async {
    Map<String, num>? storage;
    try {
      storage = await _channel.getStorageInfo();
    } catch (_) {}
    _update(() {
      _storage = storage;
      _storageLoaded = true;
    });
  }

  Future<void> _loadCache() async {
    int bytes = 0;
    try {
      bytes = await _dirSize(await getTemporaryDirectory());
    } catch (_) {}
    _update(() {
      _cacheBytes = bytes;
      _cacheLoaded = true;
    });
  }

  Future<void> _loadAppSizes() async {
    final List<String> packages =
        context.read<AppsService>().displayableApps.map((app) => app.packageName).toList();
    Map<String, num> sizes = {};
    if (packages.isNotEmpty) {
      try {
        sizes = await _channel.getAppSizes(packages);
      } catch (_) {}
    }
    _update(() {
      _appSizes = sizes;
      _sizesLoaded = true;
    });
  }

  Future<int> _dirSize(Directory dir) async {
    int total = 0;
    try {
      await for (final FileSystemEntity entity
          in dir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          try {
            total += await entity.length();
          } catch (_) {}
        }
      }
    } catch (_) {}
    return total;
  }

  Future<void> _clearCache() async {
    final int before = _cacheBytes;
    try {
      final Directory dir = await getTemporaryDirectory();
      await for (final FileSystemEntity entity
          in dir.list(recursive: true, followLinks: false)) {
        if (entity is File) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
      final int after = await _dirSize(dir);
      if (!mounted) return;
      setState(() => _cacheBytes = after);
      _showMessage(before - after > 0
          ? 'Освобождено ${_fmt(before - after)}'
          : 'Кэш уже чистый');
    } catch (_) {
      if (mounted) _showMessage('Не удалось очистить кэш');
    }
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 3),
      content: Text(text, style: const TextStyle(color: Colors.white)),
    ));
  }

  /// Размеры по-русски — с запятой в дробной части.
  String _fmt(num bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      final String gigabytes =
          (bytes / 1024 / 1024 / 1024).toStringAsFixed(1).replaceAll('.', ',');
      return gigabytes == '0,0' ? '0 Б' : '$gigabytes ГБ';
    }
    if (bytes >= 1024 * 1024) return '${(bytes / 1024 / 1024).round()} МБ';
    if (bytes >= 1024) return '${(bytes / 1024).round()} КБ';
    return '$bytes Б';
  }

  Widget _storageHeadline() {
    final Map<String, num>? storage = _storage;
    final num total = storage?['total'] ?? 0;
    final num free = storage?['free'] ?? 0;
    final double used =
        total == 0 ? 0 : ((total - free) / total).clamp(0.0, 1.0).toDouble();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          total == 0 ? 'Хранилище' : 'Свободно ${_fmt(free)} из ${_fmt(total)}',
          style: const TextStyle(
              color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),
        LinearProgressIndicator(
          value: used,
          minHeight: 10,
          backgroundColor: Colors.white12,
          color: used > 0.9 ? Colors.redAccent : const Color(0xFF36A0FA),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<App> apps = context.watch<AppsService>().displayableApps.toList()
      ..sort((app0, app1) =>
          (_appSizes[app1.packageName] ?? 0).compareTo(_appSizes[app0.packageName] ?? 0));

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
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                children: [
                  _storageHeadline(),
                  const SizedBox(height: 20),
                  const _SectionTitle('ЧТО МОЖНО ОСВОБОДИТЬ'),
                  _ActionRow(
                    autofocus: true,
                    icon: Icons.cleaning_services_outlined,
                    title: 'Кэш Дома TV',
                    subtitle: 'Временные файлы лаунчера',
                    value: _cacheLoaded ? _fmt(_cacheBytes) : '…',
                    action: 'Очистить',
                    onPressed: _clearCache,
                  ),
                  const SizedBox(height: 20),
                  const _SectionTitle('ПРИЛОЖЕНИЯ ПО РАЗМЕРУ УСТАНОВКИ'),
                  const Padding(
                    padding: EdgeInsets.only(top: 2, bottom: 8),
                    child: Text(
                        'Размер APK. Кэш и данные приложения видит и чистит '
                        'только система.',
                        style: TextStyle(color: Colors.white38, fontSize: 12)),
                  ),
                  for (final app in apps)
                    _ActionRow(
                      icon: Icons.apps,
                      title: app.name,
                      subtitle: app.sideloaded
                          ? 'Установлено вручную (APK)'
                          : app.packageName,
                      value: _sizesLoaded ? _fmt(_appSizes[app.packageName] ?? 0) : '…',
                      action: 'Инфо',
                      onPressed: () => context.read<AppsService>().openAppInfo(app),
                    ),
                  const SizedBox(height: 12),
                  const Text(
                      'В «Инфо» система предлагает очистить кэш и удалить '
                      'приложение.',
                      style: TextStyle(color: Colors.white24, fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text,
        style: const TextStyle(
            color: Colors.white70,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.2)),
  );
}

/// Строка-действие: вся строка в фокусе, ОК выполняет действие. Фокус —
/// только рамка, заливка не меняется (дизайн-гейт).
class _ActionRow extends StatefulWidget {
  final bool autofocus;
  final IconData icon;
  final String title;
  final String subtitle;
  final String value;
  final String action;
  final VoidCallback onPressed;

  const _ActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.action,
    required this.onPressed,
    this.autofocus = false,
  });

  @override
  State<_ActionRow> createState() => _ActionRowState();
}

class _ActionRowState extends State<_ActionRow> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: InkWell(
      autofocus: widget.autofocus,
      focusColor: Colors.transparent,
      hoverColor: Colors.transparent,
      onFocusChange: (focused) {
        setState(() => _focused = focused);
        // Список строит строки лениво: без прокрутки к сфокусированной строке
        // пульт не дойдёт до хвоста.
        if (focused) {
          Scrollable.ensureVisible(context,
              alignment: 0.5,
              curve: Curves.easeInOut,
              duration: const Duration(milliseconds: 100));
        }
      },
      borderRadius: BorderRadius.circular(10),
      onTap: widget.onPressed,
      child: Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.45),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: _focused ? Colors.white : Colors.white12,
            width: _focused ? 2.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(widget.icon, color: const Color(0xFFFFD54F), size: 28),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 17)),
                  const SizedBox(height: 2),
                  Text(widget.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white38, fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Text(widget.value,
                style: const TextStyle(
                    color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(width: 20),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: Colors.white12,
              ),
              child: Text(widget.action,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    ),
  );
}
