import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Компактная карточка погоды на главном экране.
/// Геолокация по IP (ipwho.is, https) → Open-Meteo (https, без ключа).
/// Кэш в SharedPreferences — обновление не чаще раза в час.
class WeatherCard extends StatefulWidget {
  const WeatherCard({super.key});

  @override
  State<WeatherCard> createState() => _WeatherCardState();
}

class _WeatherData {
  final String city;
  final double tempC;
  final int code;

  _WeatherData(this.city, this.tempC, this.code);
}

class _WeatherCardState extends State<WeatherCard> {
  _WeatherData? _data;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      const key = 'weather_cache';
      const timeKey = 'weather_cache_time';
      final cached = prefs.getString(key);
      final cachedAt = prefs.getInt(timeKey) ?? 0;
      final age = DateTime.now().millisecondsSinceEpoch - cachedAt;
      if (cached != null && age < 3600 * 1000) {
        final parts = cached.split('|');
        if (parts.length == 3) {
          setState(() {
            _data = _WeatherData(parts[0], double.parse(parts[1]), int.parse(parts[2]));
            _loading = false;
          });
          return;
        }
      }

      final geoResponse =
          await http.get(Uri.parse('https://ipwho.is/')).timeout(const Duration(seconds: 10));
      final geo = jsonDecode(utf8.decode(geoResponse.bodyBytes));
      final lat = (geo['latitude'] as num?)?.toDouble();
      final lon = (geo['longitude'] as num?)?.toDouble();
      final city = (geo['city'] as String?) ?? '';
      if (lat == null || lon == null) throw Exception('no geo');

      final weatherResponse = await http.get(
        Uri.parse(
            'https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon&current_weather=true'),
      ).timeout(const Duration(seconds: 10));
      final weather = jsonDecode(utf8.decode(weatherResponse.bodyBytes));
      final temp = (weather['current_weather']['temperature'] as num).toDouble();
      final code = (weather['current_weather']['weathercode'] as num).toInt();

      setState(() {
        _data = _WeatherData(city, temp, code);
        _loading = false;
      });
      await prefs.setString(key, '$city|$temp|$code');
      await prefs.setInt(timeKey, DateTime.now().millisecondsSinceEpoch);
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  IconData _icon(int code) {
    if (code == 0) return Icons.wb_sunny_outlined;
    if (code <= 3) return Icons.cloud_outlined;
    if (code <= 67) return Icons.grain;
    if (code <= 77) return Icons.ac_unit;
    if (code <= 82) return Icons.umbrella_outlined;
    return Icons.cloud_outlined;
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 220,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.62),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white24),
        ),
        child: _loading
            ? const Center(
                child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white38)))
            : _data == null
                ? Row(children: [
                    const Icon(Icons.cloud_off, color: Colors.white38, size: 28),
                    const SizedBox(width: 10),
                    Text('Погода недоступна',
                        style: TextStyle(
                            color: Colors.white.withOpacity(0.5), fontSize: 12)),
                  ])
                : Row(children: [
                    Icon(_icon(_data!.code), color: const Color(0xFFFFD54F), size: 34),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${_data!.tempC.round()}°C',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.bold)),
                        const SizedBox(height: 2),
                        Text(_data!.city,
                            style: TextStyle(
                                color: Colors.white.withOpacity(0.65), fontSize: 12)),
                      ],
                    ),
                  ]),
      ),
    );
  }
}
