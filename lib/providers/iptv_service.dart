import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class IptvChannel {
  final String name;
  String? logo;
  final String group;
  /// Один канал встречается в нескольких списках под разными ссылками —
  /// храним все и перебираем при ошибке воспроизведения.
  final List<String> urls;
  /// XMLTV-идентификатор канала (tvg-id) — ключ для телепрограммы (EPG).
  String? epgId;

  IptvChannel({
    required this.name,
    required this.urls,
    this.logo,
    required this.group,
    this.epgId,
  });

  bool get playable =>
      urls.any((u) => u.startsWith('http://') || u.startsWith('https://'));
}

/// Base URL of the Дома TV mirror server (prod2). Clients fetch the playlist
/// and recommended-app APKs from here instead of GitHub. When unreachable the
/// app falls back to public sources (iptv-org, GitHub releases).
const String kMirrorBaseUrl = 'https://sharingscooterrepair.shop/domatv';

/// Fetches {iptv:{url}, apps:{Name:{apk,version}}, ads:{...}} from the mirror.
/// Returns null when the mirror is not configured or unreachable.
Future<Map<String, dynamic>?> fetchMirrorManifest({http.Client? client}) async {
  final effective = client ?? http.Client();
  try {
    final response = await effective
        .get(Uri.parse('$kMirrorBaseUrl/manifest.json'))
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) return null;
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
}

/// Ad policy controlled remotely by the owner via manifest.json.
/// Ads stay OFF until the audience exists; enabling is a server-side flag,
/// no app update required.
class AdPolicy {
  static bool enabled = false;
  static int preRollEveryLaunches = 5;
  static int preRollSeconds = 8;
  static int launches = 0;

  static void apply(Map<String, dynamic>? ads) {
    if (ads == null) return;
    enabled = ads['enabled'] == true;
    preRollEveryLaunches = (ads['preRollEveryLaunches'] as num?)?.toInt() ?? 5;
    preRollSeconds = (ads['preRollSeconds'] as num?)?.toInt() ?? 8;
  }

  static bool shouldShowPreRoll() {
    if (!enabled) return false;
    launches++;
    return launches % preRollEveryLaunches == 0;
  }
}

class IptvService extends ChangeNotifier {
  /// Несколько открытых источников (официальные списки iptv-org,
  /// https://github.com/iptv-org/iptv): популярные каналы встречаются
  /// в обоих списках — если ссылка из одного умерла, плеер возьмёт ссылку
  /// из другого.
  static const defaultSources = [
    'https://iptv-org.github.io/iptv/countries/ru.m3u',
    'https://iptv-org.github.io/iptv/languages/rus.m3u',
  ];

  /// Официальный API iptv-org (https://github.com/iptv-org/api): все
  /// известные потоки каждого канала одним файлом — максимум запасных
  /// ссылок без обхода десятков плейлистов.
  static const _apiChannelsUrl = 'https://iptv-org.github.io/api/channels.json';
  static const _apiStreamsUrl = 'https://iptv-org.github.io/api/streams.json';

  static const _cacheKey = 'iptv_playlist_cache_v3';
  static const _cacheTimeKey = 'iptv_playlist_cache_time_v3';
  static const _cacheMaxAgeMs = 24 * 3600 * 1000;

  final SharedPreferences _prefs;

  List<IptvChannel> _channels = [];
  bool _loading = false;
  bool _refreshing = false;
  String? _error;

  IptvService(this._prefs);

  static IptvService? _instance;
  static IptvService get instance => _instance!;

  /// Call once from main() after SharedPreferences is ready.
  static IptvService init(final SharedPreferences prefs) {
    _instance ??= IptvService(prefs);
    return _instance!;
  }

  List<IptvChannel> get channels => List.unmodifiable(_channels);
  bool get loading => _loading;
  String? get error => _error;

  /// Федеральные каналы РФ — пресет «20 федеральных» (Free-набор).
  /// Нормализованные имена; словарь _namesRu уже перевёл их на русский.
  static const _federalNames = {
    'первыйканал', 'россия1', 'матч', 'матчтв', 'нтв', 'пятыйканал',
    'россияк', 'россия24', 'карусель', 'отр', 'твцентр', 'рентв',
    'спас', 'тв3', 'пятница', 'звезда', 'мир', 'тнт', 'музтв',
    '2х2', '2x2', 'стс', 'домашний', 'че', 'москва24', '360',
    'каналdisney', 'мульт', 'тнти', 'тнт4',
  };

  List<IptvChannel> get federalChannels => _channels
      .where((c) => _federalNames.contains(_normalizeName(c.name)))
      .toList();

  /// Лимит Free для полного списка. null = без ограничения (Pro-гейт
  /// включится вместе с биллингом Т-04 серверным флагом).
  static int? freeChannelLimit;

  List<String> get groups {
    final set = <String>{};
    for (final c in _channels) {
      set.add(c.group);
    }
    final list = set.toList()..sort();
    return list;
  }

  Future<void> load({bool forceReload = false}) async {
    if (_loading || _refreshing) return;
    _loading = true;
    _error = null;
    notifyListeners();

    final manifest = await fetchMirrorManifest();
    AdPolicy.apply(manifest?['ads'] as Map<String, dynamic>?);

    // Мгновенно показываем кэш; если он старше суток — тихо обновляемся
    // в фоне (списки iptv-org сами пополняются новыми потоками).
    final cached = _prefs.getString(_cacheKey);
    final cachedAt = _prefs.getInt(_cacheTimeKey) ?? 0;
    if (!forceReload && cached != null) {
      _channels = _decodeCache(cached);
      _loading = false;
      notifyListeners();
      if (DateTime.now().millisecondsSinceEpoch - cachedAt > _cacheMaxAgeMs) {
        unawaited(_refreshFromNetwork(manifest));
      }
      return;
    }
    await _refreshFromNetwork(manifest, initial: true);
  }

  Future<void> _refreshFromNetwork(dynamic manifest,
      {bool initial = false}) async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final mirrorUrl = (manifest != null && manifest['iptv'] is Map)
          ? '$kMirrorBaseUrl${manifest['iptv']['url']}'
          : null;
      final parts = await Future.wait([
        _tryDownload(mirrorUrl ?? ''),
        _tryDownload(defaultSources[0]),
        _tryDownload(defaultSources[1]),
      ]);
      final m3u = [for (final p in parts) if (p != null) p].join('\n');
      final apiChannels = await _loadFromApi();

      if (m3u.isEmpty && apiChannels == null) {
        if (_channels.isEmpty) {
          _error = 'Не удалось загрузить список каналов. Проверь интернет.';
        }
        return;
      }
      _channels = mergeDuplicates([...parseM3U(m3u), ...?apiChannels]);
      await _prefs.setString(_cacheKey, _encodeCache(m3u, apiChannels ?? const []));
      await _prefs.setInt(_cacheTimeKey, DateTime.now().millisecondsSinceEpoch);
    } finally {
      _refreshing = false;
      _loading = false;
      notifyListeners();
    }
  }

  Future<String?> _tryDownload(String url) async {
    if (url.isEmpty) return null;
    try {
      final response =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) return null;
      return utf8.decode(response.bodyBytes);
    } catch (_) {
      return null;
    }
  }

  /// Официальный API iptv-org: RU-каналы (не NSFW, не закрытые) со всеми
  /// их потоками. Потоки с пометками ([Geo-blocked], [Not 24/7]) пропускаем
  /// — стабильность прежде полноты.
  Future<List<IptvChannel>?> _loadFromApi() async {
    try {
      final channelsRaw = await _tryDownload(_apiChannelsUrl);
      final streamsRaw = await _tryDownload(_apiStreamsUrl);
      if (channelsRaw == null || streamsRaw == null) return null;
      final channels = jsonDecode(channelsRaw) as List;
      final streams = jsonDecode(streamsRaw) as List;

      final ru = <String, Map<String, dynamic>>{};
      for (final c in channels) {
        final map = c as Map<String, dynamic>;
        if (map['country'] == 'RU' &&
            map['is_nsfw'] != true &&
            map['closed'] == null) {
          ru[map['id'] as String] = map;
        }
      }
      final byChannel = <String, List<String>>{};
      for (final s in streams) {
        final map = s as Map<String, dynamic>;
        final ch = map['channel'] as String?;
        final url = map['url'] as String?;
        if (ch == null || url == null || !ru.containsKey(ch)) continue;
        final labels = (map['labels'] as List?)?.cast<String>() ?? const [];
        if (labels.isNotEmpty) continue;
        byChannel.putIfAbsent(ch, () => []).add(url);
      }
      final out = <IptvChannel>[];
      ru.forEach((id, map) {
        final urls = byChannel[id];
        if (urls == null || urls.isEmpty) return;
        final name = _cleanName(map['name'] as String? ?? id);
        final pretty = _namesRu[_normalizeName(name)] ?? name;
        final cats = (map['categories'] as List?)?.cast<String>() ?? const [];
        final cat = cats.isEmpty ? '' : cats.first;
        final group = cat.isEmpty
            ? 'Другие'
            : _localizeGroup(cat[0].toUpperCase() + cat.substring(1));
        out.add(IptvChannel(
            name: pretty, urls: urls, group: group, epgId: map['id'] as String));
      });
      return out.isEmpty ? null : out;
    } catch (_) {
      return null;
    }
  }

  String _encodeCache(String m3u, List<IptvChannel> api) => jsonEncode({
        'm3u': m3u,
        'api': [
          for (final c in api)
            {'n': c.name, 'u': c.urls, 'g': c.group, 'e': c.epgId},
        ],
      });

  List<IptvChannel> _decodeCache(String raw) {
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final m3u = data['m3u'] as String? ?? '';
      final api = [
        for (final e in (data['api'] as List? ?? []))
          IptvChannel(
            name: e['n'] as String,
            urls: (e['u'] as List).cast<String>(),
            group: e['g'] as String? ?? 'Другие',
            epgId: e['e'] as String?,
          ),
      ];
      return mergeDuplicates([...parseM3U(m3u), ...api]);
    } catch (_) {
      // Старый формат кэша — просто текст m3u.
      return parseM3U(raw);
    }
  }

  static const _groupRu = {
    'Music': 'Музыка',
    'News': 'Новости',
    'Entertainment': 'Развлечения',
    'Documentary': 'Документальные',
    'Movies': 'Кино',
    'Series': 'Сериалы',
    'Kids': 'Детские',
    'Cartoons': 'Мультфильмы',
    'Sports': 'Спорт',
    'General': 'Общие',
    'Religious': 'Религиозные',
    'Lifestyle': 'Стиль жизни',
    'Auto': 'Авто',
    'Business': 'Бизнес',
    'Culture': 'Культура',
    'Education': 'Образование',
    'Family': 'Семейные',
    'Travel': 'Путешествия',
    'Weather': 'Погода',
    'Comedy': 'Комедии',
    'Cooking': 'Кулинария',
    'Science': 'Наука',
    'Xmas': 'Новогодние',
    'Legislative': 'Гос. каналы',
    'Shop': 'Магазины',
    'Short': 'Короткометражки',
    'Animation': 'Анимация',
    'Outdoor': 'Природа',
    'Classic': 'Классика',
    'Local': 'Местные',
    'Relax': 'Релакс',
    'Seriesinfantiles': 'Детские сериалы',
    'Infantiles': 'Детские',
    'Deportes': 'Спорт',
    'Noticias': 'Новости',
    'Documentales': 'Документальные',
  };

  static String _localizeGroup(String g) => _groupRu[g] ?? g;

  /// Русские названия популярных каналов. Ключ — нормализованное имя
  /// (латиницей или кириллицей), значение — как показываем пользователю.
  static const _namesRu = {
    // Федеральные
    'perviykanal': 'Первый канал',
    '1kanal': 'Первый канал',
    'channelone': 'Первый канал',
    'russia1': 'Россия 1',
    'rossiya1': 'Россия 1',
    'russia2': 'Россия 2',
    'russiak': 'Россия К',
    'kultura': 'Россия К',
    'russia24': 'Россия 24',
    'vesti': 'Россия 24',
    'rtrplaneta': 'РТР Планета',
    'matchtv': 'Матч ТВ',
    'match': 'Матч!',
    'matcharena': 'Матч! Арена',
    'matcharena2': 'Матч! Арена 2',
    'matchfootball': 'Матч! Футбол',
    'matchfootball1': 'Матч! Футбол 1',
    'matchfootball2': 'Матч! Футбол 2',
    'matchfootball3': 'Матч! Футбол 3',
    'matchigra': 'Матч! Игра',
    'matchboyec': 'Матч! Боец',
    'matchplanet': 'Матч! Планета',
    'tnt': 'ТНТ',
    '2x2': '2х2',
    '2х2': '2х2',
    'tnt4': 'ТНТ4',
    'tntmusic': 'ТНТ Music',
    'sts': 'СТС',
    'ctc': 'СТС',
    'ntv': 'НТВ',
    'rentv': 'РЕН ТВ',
    'pyatnica': 'Пятница!',
    'friday': 'Пятница!',
    'tv3': 'ТВ-3',
    'тв3': 'ТВ-3',
    'zvezda': 'Звезда',
    'tvcenter': 'ТВ Центр',
    'domashniy': 'Домашний',
    'domashny': 'Домашний',
    'che': 'Че',
    'muztv': 'Муз-ТВ',
    'karusel': 'Карусель',
    'kanaldisney': 'Канал Disney',
    'disneychannel': 'Канал Disney',
    'otr': 'ОТР',
    'obshchestvennoetelevidenie': 'ОТР',
    'moskva24': 'Москва 24',
    'moscow24': 'Москва 24',
    '360': '360°',
    'rbctv': 'РБК',
    'rbc': 'РБК',
    'izvestia': 'Известия',
    'izvestiya': 'Известия',
    'mir': 'Мир',
    'mir24': 'Мир 24',
    '5kanal': 'Пятый канал',
    'pyatyykanal': 'Пятый канал',
    'tvrain': 'Дождь',
    // Кино и музыка
    'evrokino': 'Еврокино',
    'kinotv': 'Кино ТВ',
    'kinomania': 'Киномания',
    'kinopokaz': 'Кинопоказ',
    'domkino': 'Дом кино',
    'muzykapervogo': 'Музыка Первого',
    'muzikapervogo': 'Музыка Первого',
    'lyaminor': 'Ля-Минор',
    'chanson': 'Шансон',
    // Детские
    'mult': 'Мульт',
    'multimania': 'Мультимания',
    'radostmoya': 'Радость моя',
    // Познавательные
    'istoriya': 'История',
    'zhivayaplaneta': 'Живая планета',
    'usadba': 'Усадьба',
    'ohotairybalka': 'Охота и рыбалка',
    'techno24': 'Техно 24',
    'nanotv': 'Нано ТВ',
    '24doc': '24 Док',
    'doctor': 'Доктор',
    // Спорт и религия
    'khl': 'КХЛ',
    'khlprime': 'КХЛ Прайм',
    'soyuz': 'Союз',
    'spas': 'Спас',
    // Русскоязычные каналы других стран
    'inter': 'Интер',
    'ukraina24': 'Украина 24',
  };

  /// Убираем служебные суффиксы iptv-org: (1080p), [Geo-blocked], [Not 24/7].
  static String _cleanName(String raw) {
    var n = raw;
    n = n.replaceAll(RegExp(r'\[[^\]]*\]'), '');
    n = n.replaceAll(RegExp(r'\(\d{3,4}p\)'), '');
    n = n.replaceAll(RegExp(r'\s+'), ' ').trim();
    return n;
  }

  /// Нормализация для словаря и склейки дублей: нижний регистр, только
  /// буквы и цифры (латиница + кириллица).
  static String _normalizeName(String name) {
    var n = name.toLowerCase().replaceAll('ё', 'е');
    n = n.replaceAll(RegExp(r'[^a-zа-я0-9]'), '');
    return n;
  }

  static List<IptvChannel> parseM3U(String content) {
    final channels = <IptvChannel>[];
    String? name;
    String? logo;
    String? epgId;
    String group = 'Другое';

    for (final rawLine in content.split('\n')) {
      final line = rawLine.trim();
      if (line.startsWith('#EXTINF')) {
        final logoMatch = RegExp(r'tvg-logo="([^"]*)"').firstMatch(line);
        final groupMatch = RegExp(r'group-title="([^"]*)"').firstMatch(line);
        final epgMatch = RegExp(r'tvg-id="([^"]*)"').firstMatch(line);
        logo = logoMatch?.group(1);
        epgId = epgMatch?.group(1);
        final g = groupMatch?.group(1);
        // iptv-org пишет списки групп через ';': берём первую (главную).
        final firstGroup = (g ?? '').split(';').first.trim();
        group = firstGroup.isEmpty ? 'Другое' : _localizeGroup(firstGroup);
        final commaIndex = line.lastIndexOf(',');
        name = commaIndex >= 0 ? line.substring(commaIndex + 1).trim() : null;
      } else if (line.isNotEmpty && !line.startsWith('#')) {
        final url = line;
        if (name != null && name.isNotEmpty && url.startsWith('http')) {
          final clean = _cleanName(name);
          final pretty = _namesRu[_normalizeName(clean)] ?? clean;
          channels.add(IptvChannel(
            name: pretty,
            urls: [url],
            logo: (logo == null || logo.isEmpty) ? null : logo,
            group: group,
            epgId: (epgId == null || epgId.isEmpty) ? null : epgId,
          ));
        }
        name = null;
        logo = null;
        epgId = null;
        group = 'Другое';
      }
    }
    return channels;
  }

  /// Склейка нескольких списков: каналы с одинаковым именем получают
  /// несколько запасных ссылок (urls).
  static List<IptvChannel> mergeDuplicates(List<IptvChannel> input) {
    final byKey = <String, IptvChannel>{};
    final order = <String>[];
    for (final ch in input) {
      final key = _normalizeName(ch.name);
      final existing = byKey[key];
      if (existing == null) {
        byKey[key] = ch;
        order.add(key);
      } else {
        for (final url in ch.urls) {
          if (!existing.urls.contains(url)) {
            existing.urls.add(url);
          }
        }
        if (existing.logo == null && ch.logo != null) {
          existing.logo = ch.logo;
        }
        if (existing.epgId == null && ch.epgId != null) {
          existing.epgId = ch.epgId;
        }
      }
    }
    return order.map((k) => byKey[k]!).toList();
  }
}
