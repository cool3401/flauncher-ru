import 'dart:async';

import 'package:flauncher/models/rtsp_camera.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// Открыть RTSP-поток тем же плеером, которым потом смотрим: проверка до
/// сохранения совпадает с реальным просмотром.
Future<bool> testRtspStream(String url,
    {Duration timeout = const Duration(seconds: 15)}) async {
  final VideoPlayerController controller =
      VideoPlayerController.networkUrl(Uri.parse(url));
  try {
    await controller.initialize().timeout(timeout);
    return controller.value.isInitialized && !controller.value.hasError;
  } catch (_) {
    return false;
  } finally {
    await controller.dispose();
  }
}

enum _Brand { tapo, dahua, other }

enum _TestState { idle, running, ok, fail }

/// Мастер «Добавить камеру» (Т-18): бренд с шаблоном адреса, данные камеры,
/// готовый адрес потока и проверка соединения до сохранения.
class AddCameraScreen extends StatefulWidget {
  /// Порядковый номер для имени по умолчанию — «Камера N».
  final int number;

  const AddCameraScreen({super.key, required this.number});

  @override
  State<AddCameraScreen> createState() => _AddCameraScreenState();
}

class _AddCameraScreenState extends State<AddCameraScreen> {
  _Brand _brand = _Brand.tapo;

  /// false — основной поток (высокое качество), true — дополнительный.
  bool _subStream = false;
  bool _manual = false;
  _TestState _test = _TestState.idle;

  late final TextEditingController _name =
      TextEditingController(text: 'Камера ${widget.number}');
  final TextEditingController _ip = TextEditingController();
  final TextEditingController _port = TextEditingController(text: '554');
  final TextEditingController _user = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _manualUrl = TextEditingController(text: 'rtsp://');

  List<TextEditingController> get _controllers =>
      [_name, _ip, _port, _user, _password, _manualUrl];

  @override
  void initState() {
    super.initState();
    // Адрес потока пересобирается из полей — экран перерисовывается при вводе.
    for (final TextEditingController controller in _controllers) {
      controller.addListener(_onFieldChanged);
    }
  }

  void _onFieldChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final TextEditingController controller in _controllers) {
      controller.removeListener(_onFieldChanged);
      controller.dispose();
    }
    super.dispose();
  }

  String get _composedUrl {
    final String host = _ip.text.trim();
    final String port = _port.text.trim();
    final String user = _user.text.trim();
    final String password = _password.text;
    final String auth = user.isEmpty
        ? ''
        : '${Uri.encodeComponent(user)}:${Uri.encodeComponent(password)}@';
    final String portPart = port.isEmpty ? '' : ':$port';

    return switch (_brand) {
      // Официальный FAQ TP-Link №724: rtsp://IP/stream1 — высокое качество,
      // stream2 — низкое; порт RTSP по умолчанию 554.
      _Brand.tapo => 'rtsp://$auth$host$portPart/${_subStream ? 'stream2' : 'stream1'}',
      // DahuaWiki «RTSP via VLC»: канал считается с 1, subtype 0 — основной
      // поток, 1 — первый дополнительный; пароль не может содержать «#».
      _Brand.dahua =>
        'rtsp://$auth$host$portPart/cam/realmonitor?channel=1&subtype=${_subStream ? 1 : 0}',
      _Brand.other => _manualUrl.text.trim(),
    };
  }

  String get _url =>
      (_manual || _brand == _Brand.other) ? _manualUrl.text.trim() : _composedUrl;

  /// Адрес для показа на экране — пароль скрыт.
  String get _urlPreview {
    final String password = _password.text;
    if (password.isEmpty) return _url;
    return _url
        .replaceAll(Uri.encodeComponent(password), '••••')
        .replaceAll(password, '••••');
  }

  void _resetTest() {
    if (_test != _TestState.idle) setState(() => _test = _TestState.idle);
  }

  void _selectBrand(_Brand brand) {
    if (brand == _Brand.other) {
      _manualUrl.text = 'rtsp://';
    }
    setState(() {
      _brand = brand;
      if (brand == _Brand.other) _manual = false;
      _test = _TestState.idle;
    });
  }

  void _toggleManual() {
    // Текст поля меняется вне setState: его слушатель сам вызовет перерисовку.
    final bool manual = !_manual;
    if (manual) _manualUrl.text = _composedUrl;
    setState(() {
      _manual = manual;
      _test = _TestState.idle;
    });
  }

  Future<void> _runTest() async {
    final String url = _url;
    setState(() => _test = _TestState.running);
    final bool ok = await testRtspStream(url);
    if (!mounted) return;
    setState(() => _test = ok ? _TestState.ok : _TestState.fail);
  }

  void _save() {
    final String url = _url;
    if (!url.startsWith('rtsp://') || url.length <= 'rtsp://'.length) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        duration: Duration(seconds: 3),
        content: Text('Укажите адрес потока вида rtsp://…',
            style: TextStyle(color: Colors.white)),
      ));
      return;
    }
    final String name = _name.text.trim();
    Navigator.of(context).pop(
        RtspCamera(name.isEmpty ? 'Камера ${widget.number}' : name, url));
  }

  Widget _field(String label, TextEditingController controller,
      {TextInputType? keyboardType, bool obscureText = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        obscureText: obscureText,
        cursorColor: Colors.white,
        style: const TextStyle(color: Colors.white, fontSize: 16),
        onChanged: (_) => _resetTest(),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: Colors.white70),
          enabledBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: Colors.white24)),
          focusedBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: Colors.white)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool composed = _brand != _Brand.other && !_manual;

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
                  const Text('Добавить камеру',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                children: [
                  SizedBox(
                    width: 320,
                    child: _field('Название', _name),
                  ),
                  const SizedBox(height: 4),
                  const _FormLabel('Бренд камеры'),
                  Row(
                    children: [
                      _ChoiceChip(
                        label: 'TP-Link Tapo',
                        selected: _brand == _Brand.tapo,
                        autofocus: true,
                        onTap: () => _selectBrand(_Brand.tapo),
                      ),
                      const SizedBox(width: 12),
                      _ChoiceChip(
                        label: 'Dahua',
                        selected: _brand == _Brand.dahua,
                        onTap: () => _selectBrand(_Brand.dahua),
                      ),
                      const SizedBox(width: 12),
                      _ChoiceChip(
                        label: 'Другая камера',
                        selected: _brand == _Brand.other,
                        onTap: () => _selectBrand(_Brand.other),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (_brand == _Brand.other || _manual)
                    _field('RTSP-адрес камеры', _manualUrl, keyboardType: TextInputType.url)
                  else ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: _field('IP-адрес камеры', _ip, keyboardType: TextInputType.url),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _field('Порт RTSP', _port, keyboardType: TextInputType.number),
                        ),
                      ],
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _field('Логин', _user),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _field('Пароль', _password, obscureText: true),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 4),
                  const _FormLabel('Качество потока'),
                  Row(
                    children: [
                      _ChoiceChip(
                        label: 'Высокое',
                        selected: !_subStream,
                        onTap: () => setState(() {
                          _subStream = false;
                          _test = _TestState.idle;
                        }),
                      ),
                      const SizedBox(width: 12),
                      _ChoiceChip(
                        label: 'Экономное',
                        selected: _subStream,
                        onTap: () => setState(() {
                          _subStream = true;
                          _test = _TestState.idle;
                        }),
                      ),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                        'Экономное — дополнительный поток ниже разрешением: '
                        'помогает при слабом Wi-Fi.',
                        style: TextStyle(color: Colors.white38, fontSize: 12)),
                  ),
                  const SizedBox(height: 18),
                  const _FormLabel('Адрес потока'),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.45),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Text(_urlPreview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Color(0xFF7FC4FF), fontSize: 15)),
                  ),
                  if (composed)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: TextButton.icon(
                        onPressed: _toggleManual,
                        icon: const Icon(Icons.edit_outlined, color: Colors.white70, size: 18),
                        label: const Text('Изменить адрес вручную',
                            style: TextStyle(color: Colors.white70, fontSize: 13)),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: TextButton.icon(
                        onPressed: _brand == _Brand.other ? null : _toggleManual,
                        icon: const Icon(Icons.build_outlined, color: Colors.white70, size: 18),
                        label: const Text('Собрать адрес из данных камеры',
                            style: TextStyle(color: Colors.white70, fontSize: 13)),
                      ),
                    ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      ElevatedButton.icon(
                        onPressed: _test == _TestState.running ? null : _runTest,
                        icon: const Icon(Icons.wifi_tethering),
                        label: const Text('Проверить соединение'),
                      ),
                      const SizedBox(width: 16),
                      ElevatedButton.icon(
                        onPressed: _test == _TestState.running ? null : _save,
                        icon: const Icon(Icons.check),
                        label: const Text('Сохранить'),
                      ),
                    ],
                  ),
                  if (_test != _TestState.idle) ...[
                    const SizedBox(height: 14),
                    _testResult(),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _testResult() {
    const TextStyle green = TextStyle(color: Color(0xFF6FCF97));
    const TextStyle red = TextStyle(color: Colors.redAccent);

    if (_test == _TestState.running) {
      return const Row(children: [
        SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white70)),
        SizedBox(width: 12),
        Text('Подключаемся к камере…', style: TextStyle(color: Colors.white70)),
      ]);
    }
    if (_test == _TestState.ok) {
      return const Row(children: [
        Icon(Icons.check_circle, color: Color(0xFF6FCF97)),
        SizedBox(width: 12),
        Expanded(
            child: Text('Камера отвечает, поток открывается. Можно сохранять.',
                style: green)),
      ]);
    }
    if (_test == _TestState.fail) {
      return const Row(children: [
        Icon(Icons.error_outline, color: Colors.redAccent),
        SizedBox(width: 12),
        Expanded(
            child: Text(
                'Нет ответа. Проверьте IP, порт, логин и пароль и то, что '
                'камера и телевизор в одной сети.',
                style: red)),
      ]);
    }
    return const SizedBox.shrink();
  }
}

class _FormLabel extends StatelessWidget {
  final String text;

  const _FormLabel(this.text);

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

/// Выбранный вариант — белая заливка, фокус пульта — только рамка.
class _ChoiceChip extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool autofocus;

  const _ChoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.autofocus = false,
  });

  @override
  State<_ChoiceChip> createState() => _ChoiceChipState();
}

class _ChoiceChipState extends State<_ChoiceChip> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => InkWell(
    autofocus: widget.autofocus,
    focusColor: Colors.transparent,
    hoverColor: Colors.transparent,
    onFocusChange: (focused) => setState(() => _focused = focused),
    borderRadius: BorderRadius.circular(20),
    onTap: widget.onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: BoxDecoration(
        color: widget.selected ? Colors.white : Colors.black.withOpacity(0.45),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _focused ? Colors.white : Colors.white24,
          width: _focused ? 2.5 : 1,
        ),
      ),
      child: Text(widget.label,
          style: TextStyle(
              color: widget.selected ? Colors.black : Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w600)),
    ),
  );
}

/// Справка «Как подключить камеру» (Т-18). Форматы адресов — только по
/// официальной документации производителей; для остальных брендов адрес
/// ищется в руководстве или приложении камеры.
class CameraHelpScreen extends StatelessWidget {
  const CameraHelpScreen({super.key});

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
                  const Text('Как подключить камеру',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                children: const [
                  _HelpSection(
                    number: '1',
                    title: 'Какие камеры подходят',
                    paragraphs: [
                      'IP-камера или видеорегистратор (NVR), который отдаёт видео по RTSP. '
                          'Проверить просто: в приложении или инструкции камеры должен быть '
                          'раздел «RTSP», «ONVIF» или «Просмотр на компьютере / NVR».',
                      'Поддержка RTSP зависит от модели камеры: есть ли поток у вашей '
                          'модели, указано в её инструкции.',
                    ],
                  ),
                  _HelpSection(
                    number: '2',
                    title: 'Что нужно узнать',
                    paragraphs: [
                      'IP-адрес камеры — в приложении бренда или в списке устройств роутера.',
                      'Порт RTSP — обычно 554, если его не меняли в настройках камеры.',
                      'Логин и пароль учётной записи камеры. Это отдельный аккаунт для '
                          'просмотра: у TP-Link он создаётся в приложении Tapo и называется '
                          '«Аккаунт камеры».',
                    ],
                  ),
                  _HelpSection(
                    number: '3',
                    title: 'TP-Link Tapo',
                    paragraphs: [
                      'Адрес потока: высокое качество — rtsp://IP-камеры/stream1, '
                          'более низкое — rtsp://IP-камеры/stream2. Если программа требует '
                          'порт, укажите :554. Логин и пароль — аккаунт камеры из приложения Tapo.',
                      'По официальной инструкции TP-Link (FAQ «Tapo Camera ONVIF and RTSP '
                          'Common Questions»).',
                    ],
                  ),
                  _HelpSection(
                    number: '4',
                    title: 'Dahua',
                    paragraphs: [
                      'Адрес потока: rtsp://логин:пароль@IP-камеры:554/cam/realmonitor?channel=1&subtype=0',
                      'Канал считается с 1. subtype=0 — основной поток, subtype=1 — '
                          'дополнительный ниже разрешением. Пароль не может содержать знак #.',
                      'По официальной вики Dahua (DahuaWiki, «RTSP via VLC»).',
                    ],
                  ),
                  _HelpSection(
                    number: '5',
                    title: 'Другие бренды — Hikvision, EZVIZ, Imou и остальные',
                    paragraphs: [
                      'Точный адрес для вашей модели смотрите в руководстве или приложении '
                          'камеры — в разделах RTSP, ONVIF или «Просмотр на ПК / NVR».',
                      'Найденный адрес вставьте в мастере, выбрав «Другая камера», и нажмите '
                          '«Проверить соединение».',
                    ],
                  ),
                  _HelpSection(
                    number: '6',
                    title: 'Если не подключается',
                    paragraphs: [
                      'Камера и телевизор должны быть в одной сети — на одном роутере. '
                          'Гостевая сеть Wi-Fi часто изолирует устройства.',
                      'Проверьте, что аккаунт камеры включён и в нём нет лишних пробелов.',
                      'Выберите качество «Экономное» — дополнительный поток легче для Wi-Fi.',
                      'У Dahua пароль не может содержать знак #. Если камера всё равно не '
                          'отвечает — обновите её прошивку.',
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Секция справки: сама в фокусе, чтобы лист прокручивался стрелками пульта.
class _HelpSection extends StatefulWidget {
  final String number;
  final String title;
  final List<String> paragraphs;

  const _HelpSection({
    required this.number,
    required this.title,
    required this.paragraphs,
  });

  @override
  State<_HelpSection> createState() => _HelpSectionState();
}

class _HelpSectionState extends State<_HelpSection> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: InkWell(
      focusColor: Colors.transparent,
      hoverColor: Colors.transparent,
      onFocusChange: (focused) {
        setState(() => _focused = focused);
        // Список строит секции лениво: без прокрутки к сфокусированной секции
        // пульт не дойдёт до конца справки.
        if (focused) {
          Scrollable.ensureVisible(context,
              alignment: 0.5,
              curve: Curves.easeInOut,
              duration: const Duration(milliseconds: 100));
        }
      },
      borderRadius: BorderRadius.circular(10),
      onTap: () {},
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.45),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: _focused ? Colors.white : Colors.white12,
            width: _focused ? 2.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${widget.number}. ',
                    style: const TextStyle(
                        color: Color(0xFFFFD54F),
                        fontSize: 18,
                        fontWeight: FontWeight.bold)),
                Expanded(
                  child: Text(widget.title,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final paragraph in widget.paragraphs)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(paragraph,
                    style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.35)),
              ),
          ],
        ),
      ),
    ),
  );
}
