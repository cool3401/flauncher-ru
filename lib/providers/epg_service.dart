import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Телепрограмма (EPG, Т-10). XMLTV-файл собирает контейнер iptv-org/epg
/// на зеркале (см. server/docker-compose): /domatv/epg/guide.xml.gz.
/// Скачиваем раз в сутки, парсим в изоляте (файл большой), отдаём
/// «сейчас в эфире / далее» по tvg-id канала.
class EpgService extends ChangeNotifier {
  static const _path = '/epg/guide.xml.gz';
  static const _refreshAfter = Duration(hours: 24);

  EpgService._();

  static final EpgService instance = EpgService._();

  /// tvg-id → [(start, stop, title)]
  Map<String, List<List<dynamic>>> _byChannel = {};
  DateTime? _loadedAt;
  bool _loading = false;

  bool get ready => _byChannel.isNotEmpty;

  /// («сейчас», «далее») для канала; null — нет данных.
  (String, String?)? programmeFor(String? epgId, DateTime now) {
    if (epgId == null) return null;
    final list = _byChannel[epgId];
    if (list == null || list.isEmpty) return null;
    String? current;
    String? next;
    for (final entry in list) {
      final start = entry[0] as DateTime;
      final stop = entry[1] as DateTime?;
      final title = entry[2] as String;
      if (now.isAfter(start) && (stop == null || now.isBefore(stop))) {
        current = title;
        continue;
      }
      if (current != null && now.isBefore(start)) {
        next = title;
        break;
      }
    }
    if (current == null && list.isNotEmpty) {
      // до начала первой передачи: показываем ближайшую
      final first = list.first;
      if (now.isBefore(first[0] as DateTime)) next = first[2] as String;
    }
    return current == null && next == null ? null : (current ?? '', next);
  }

  Future<void> load() async {
    if (_loading || ready) return;
    _loading = true;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/guide.xml.gz');
      final fresh = await file.exists() &&
          DateTime.now().difference(await file.lastModified()) < _refreshAfter;
      if (!fresh) {
        final response = await http
            .get(Uri.parse('$kMirrorBasePath$_path'))
            .timeout(const Duration(seconds: 60));
        if (response.statusCode != 200 || response.bodyBytes.isEmpty) return;
        await file.writeAsBytes(response.bodyBytes);
      }
      if (!await file.exists()) return;
      final bytes = await file.readAsBytes();
      _byChannel = await Isolate.run(() => parseXmltv(bytes));
      _loadedAt = DateTime.now();
      notifyListeners();
    } catch (_) {
      // EPG не критичен: отсутствие файла или ошибки сети не мешаем плееру.
    } finally {
      _loading = false;
    }
  }

  /// Путь до базового адреса зеркала берём из iptv_service (единая точка).
  static String get kMirrorBasePath =>
      'https://sharingscooterrepair.shop/domatv';
}

/// Парсер XMLTV → {channel: [(start, stop, title)]}. Выполняется в изоляте.
Map<String, List<List<dynamic>>> parseXmltv(List<int> gzBytes) {
  final bytes = gzip.decode(gzBytes);
  final xml = String.fromCharCodes(bytes);
  final result = <String, List<List<dynamic>>>{};
  final programmeRe = RegExp(
    r'<programme start="([^"]+)"(?: stop="([^"]+)")?[^>]*channel="([^"]+)"[^>]*>\s*<title[^>]*>(.*?)</title>',
    dotAll: true,
  );
  for (final m in programmeRe.allMatches(xml)) {
    final start = _parseXmltvDate(m.group(1)!);
    if (start == null) continue;
    final stop = _parseXmltvDate(m.group(2) ?? '');
    final channel = m.group(3)!;
    var title = m.group(4) ?? '';
    title = title
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .trim();
    result.putIfAbsent(channel, () => []).add([start, stop, title]);
  }
  for (final list in result.values) {
    list.sort((a, b) => (a[0] as DateTime).compareTo(b[0] as DateTime));
  }
  return result;
}

DateTime? _parseXmltvDate(String raw) {
  if (raw.isEmpty) return null;
  // Формат XMLTV: 20261206093000 +0300
  final m = RegExp(r'^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})\s*([+-]\d{4})?$')
      .firstMatch(raw);
  if (m == null) return null;
  try {
    // Время в файле записано в таймзоне канала: сначала восстанавливаем
    // «настенные» компоненты как UTC, затем убираем смещение и переводим
    // в таймзону устройства.
    final wall = DateTime.utc(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
      int.parse(m.group(4)!),
      int.parse(m.group(5)!),
      int.parse(m.group(6)!),
    );
    final tz = m.group(7);
    if (tz == null || tz.isEmpty) return wall.toLocal();
    final sign = tz[0] == '-' ? -1 : 1;
    final hours = int.parse(tz.substring(1, 3));
    final minutes = int.parse(tz.substring(3, 5));
    return wall.subtract(Duration(minutes: sign * (hours * 60 + minutes)))
        .toLocal();
  } catch (_) {
    return null;
  }
}
