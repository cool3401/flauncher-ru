import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../flauncher_channel.dart';
import '../providers/apps_service.dart';
import 'tile_card.dart';

/// Магазины, которые карточка умеет открывать, в порядке предпочтения.
/// О магазине нужно знать только имя пакета: карточка запускает его
/// стандартной командой Android (launch intent) и ничего не предполагает о
/// внутреннем API магазина. Схема ссылок RuStore для перехода к карточке
/// приложения в официальной документации не описана — поэтому нет.
/// ru.vk.store.tv — RuStore TV (имя проверено на телевизоре, dumpsys package);
/// com.android.vending — Google Play для телевизоров с сервисами Google.
const List<String> _storePackages = <String>['ru.vk.store.tv', 'com.android.vending'];

const Map<String, String> _storeNames = <String, String>{
  'ru.vk.store.tv': 'RuStore',
  'com.android.vending': 'Google Play',
};

/// Карточка «Магазин приложений» — всегда последняя в первой секции.
class StoreCard extends StatelessWidget {
  const StoreCard({super.key});

  @override
  Widget build(BuildContext context) {
    final AppsService appsService = context.watch<AppsService>();
    final List<String> installed =
        _storePackages.where(appsService.isInstalled).toList();

    return TileCard(
      icon: Icons.storefront_outlined,
      iconColor: const Color(0xFFFFD54F),
      title: 'Магазин приложений',
      shortTitle: 'Магазин',
      subtitle: installed.isEmpty
          ? 'RuStore не установлен'
          : installed.map((package) => _storeNames[package] ?? package).join(', '),
      onTap: () => openAppStore(context, installed),
    );
  }
}

/// Открывает магазин приложений; если магазинов несколько — предлагает выбрать.
Future<void> openAppStore(BuildContext context, List<String> installed) async {
  if (installed.isEmpty) {
    await _showMissingStore(context);
    return;
  }

  String store = installed.first;
  if (installed.length > 1) {
    final String? chosen = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Какой магазин открыть?'),
        children: [
          for (final String package in installed)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(package),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(_storeNames[package] ?? package,
                    style: const TextStyle(color: Colors.white, fontSize: 16)),
              ),
            ),
        ],
      ),
    );
    if (chosen == null) return;
    store = chosen;
  }

  try {
    await FLauncherChannel().launchApp(store);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(seconds: 3),
        content: Text('Не удалось открыть ${_storeNames[store] ?? store}'),
      ));
    }
  }
}

/// Магазина на телевизоре нет. Единственный официальный способ поставить
/// RuStore TV — APK с флешки, облака или через ADB; ссылка на инструкцию:
/// https://www.rustore.ru/help/users/start/install-on-tv/install-apk-on-tv
Future<void> _showMissingStore(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Магазин приложений не установлен'),
      content: const Text(
        'Скачайте RuStore TV на телефоне или компьютере и установите на '
        'телевизор с флешки.\n\n'
        'Пошаговая инструкция — в справочном центре RuStore: rustore.ru/help, '
        'раздел «Как установить RuStore на Android TV».',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Понятно'),
        ),
      ],
    ),
  );
}
