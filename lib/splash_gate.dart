import 'dart:async';

import 'package:flauncher/flauncher_channel.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Брендовая заставка «Дома TV» — только при загрузке телевизора.
///
/// Системный launch-фон (launch_background.xml) — сплошной тёмный без
/// логотипа, он мелькает при каждом пересоздании процесса лаунчера. Логотип
/// же рисуем здесь, из Flutter, и только когда изменился BOOT_COUNT
/// (Settings.Global) — то есть один раз за включение телевизора. Выход из
/// приложений (процесс жив) заставку не показывает.
class SplashGate extends StatefulWidget {
  final Widget child;

  const SplashGate({super.key, required this.child});

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  static const _bootKey = 'splash_last_boot_count';
  bool _visible = true;
  double _opacity = 1.0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _decide();
  }

  Future<void> _decide() async {
    final prefs = await SharedPreferences.getInstance();
    int bootCount;
    try {
      bootCount = await FLauncherChannel().getBootCount();
    } catch (_) {
      bootCount = -1;
    }
    final last = prefs.getInt(_bootKey);
    if (last != bootCount) {
      // Свежая загрузка ТВ (или первый запуск) — показываем заставку.
      await prefs.setInt(_bootKey, bootCount);
      _timer = Timer(const Duration(milliseconds: 2600), _fadeOut);
    } else {
      // Перезапуск процесса в рамках той же загрузки — без заставки.
      if (mounted) setState(() => _visible = false);
    }
  }

  void _fadeOut() {
    if (!mounted) return;
    setState(() => _opacity = 0.0);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        IgnorePointer(
          // Пока заставка видна — не мешает пульту, после исчезновения —
          // не существует ни визуально, ни для фокуса.
          ignoring: _visible,
          child: AnimatedOpacity(
            opacity: _visible ? _opacity : 0.0,
            duration: const Duration(milliseconds: 600),
            onEnd: () {
              if (_opacity == 0.0 && mounted) setState(() => _visible = false);
            },
            child: Container(
              color: const Color(0xFF011526),
              alignment: Alignment.center,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset('assets/doma_tv_logo.png', width: 160, height: 160),
                  const SizedBox(height: 20),
                  const Text('Дома TV',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 34,
                          fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
