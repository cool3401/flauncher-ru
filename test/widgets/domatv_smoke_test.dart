// Дымовой тест экранов Дома TV: реальные виджеты в тестовом окне телевизора
// (960×540 dp). Ловит ошибки компоновки и поведения пульта до установки на ТВ.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flauncher/models/app.dart';
import 'package:flauncher/models/category.dart';
import 'package:flauncher/providers/apps_service.dart';
import 'package:flauncher/providers/settings_service.dart';
import 'package:flauncher/widgets/app_card.dart';
import 'package:flauncher/widgets/apps_grid.dart';
import 'package:flauncher/widgets/cameras_screen.dart';
import 'package:flauncher/widgets/camera_setup.dart';
import 'package:flauncher/widgets/category_row.dart';
import 'package:flauncher/widgets/optimizer_screen.dart';
import 'package:flauncher/widgets/store_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const MethodChannel _channel = MethodChannel('me.efesser.flauncher/method');

class _FakeAppsService extends ChangeNotifier implements AppsService {
  final List<App> apps;
  final Set<String> installed;

  _FakeAppsService(this.apps, this.installed);

  @override
  bool get initialized => true;

  @override
  List<App> get displayableApps => apps;

  @override
  bool isInstalled(String packageName) => installed.contains(packageName);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('AppsService.${invocation.memberName}');
}

class _FakeSettingsService extends ChangeNotifier implements SettingsService {
  @override
  bool get showCategoryTitles => true;

  @override
  bool get appHighlightAnimationEnabled => false;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('SettingsService.${invocation.memberName}');
}

List<App> _apps(int count) => [
      for (int i = 1; i <= count; i++)
        App(name: 'Приложение $i', packageName: 'org.example.app$i', version: '1.$i.0', hidden: false),
    ];

/// Пустой каталог вместо кэша приложения. В тестах системный канал
/// path_provider без заглушки не отвечает никогда (а не падает) — реальный
/// экран навсегда остался бы в «…». С hang: true не отвечает и заглушка.
class _FakePathProvider extends PathProviderPlatform {
  final String path;
  final bool hang;

  _FakePathProvider(this.path, {this.hang = false});

  @override
  Future<String?> getTemporaryPath() async {
    if (hang) return Completer<String?>().future;
    return path;
  }
}

List<MethodCall> _calls = [];

Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  List<App> apps = const [],
  Set<String> installed = const {'ru.vk.store.tv'},
  // cacheHang: подсчёт кэша никогда не отвечает; realAsync: экран ставится в
  // настоящем событийном цикле, чтобы чтение каталога кэша успело закончиться.
  bool cacheHang = false,
  bool realAsync = false,
}) async {
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  _calls = [];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (MethodCall call) async {
    _calls.add(call);
    switch (call.method) {
      case 'getStorageInfo':
        return {'total': 32000000000, 'free': 12000000000};
      case 'getAppSizes':
        return {'org.example.app1': 500000000, 'org.example.app2': 100000000};
      case 'launchApp':
        return true;
    }
    return null;
  });
  addTearDown(() =>
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, null));

  final String cachePath = '${Directory.systemTemp.path}/domatv_smoke_cache';
  Directory(cachePath).createSync(recursive: true);
  PathProviderPlatform.instance = _FakePathProvider(cachePath, hang: cacheHang);
  addTearDown(() => Directory(cachePath).deleteSync(recursive: true));

  final Widget app = MultiProvider(
    providers: [
      ChangeNotifierProvider<AppsService>.value(value: _FakeAppsService(apps, installed)),
      ChangeNotifierProvider<SettingsService>.value(value: _FakeSettingsService()),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('ru'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: screen),
    ),
  );
  if (realAsync) {
    await tester.runAsync(() async {
      await tester.pumpWidget(app);
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
  } else {
    await tester.pumpWidget(app);
  }
  await tester.pump();
}

/// Держит ли карточка фокус пульта (у созданных InkWell узлов нет публичной
/// ссылки на focusNode — смотрим, находится ли активный узел внутри карточки).
bool _cardFocused(WidgetTester tester, Finder card) {
  final BuildContext? context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return false;
  final Element root = tester.element(card);
  bool found = false;
  context.visitAncestorElements((Element element) {
    if (identical(element, root)) {
      found = true;
      return false;
    }
    return true;
  });
  return found;
}

bool _onScreen(WidgetTester tester, Finder finder) {
  final Rect rect = tester.getRect(finder);
  return rect.left >= 0 && rect.top >= 0 && rect.right <= 960 && rect.bottom <= 540;
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key, int times) async {
  for (int i = 0; i < times; i++) {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }
}

void main() {
  group('первая секция — ряд', () {
    testWidgets('каналы первыми, магазин последним, пульт доезжает до магазина', (tester) async {
      final List<App> apps = _apps(8);
      await _pump(
        tester,
        CategoryRow(
          category: Category.withApplications(name: 'Приложения', applications: apps),
          applications: apps,
          showTvChannels: true,
          showStore: true,
        ),
        apps: apps,
      );

      expect(find.text('Приложения'), findsOneWidget);
      expect(find.byType(TvChannelsCard), findsOneWidget);
      expect(find.byType(AppCard), findsWidgets);
      expect(_cardFocused(tester, find.byType(TvChannelsCard)), isTrue,
          reason: 'первичный фокус — у «ТВ Каналов», а не у первого приложения');

      // За экраном видны не все карточки: фокус должен дойти до магазина
      // через прокрутку ленивого ряда.
      await _press(tester, LogicalKeyboardKey.arrowRight, 12);
      expect(find.byType(StoreCard), findsOneWidget);
      expect(_cardFocused(tester, find.byType(StoreCard)), isTrue);
      expect(_onScreen(tester, find.byType(StoreCard)), isTrue);

      // Назад — снова до «ТВ Каналов».
      await _press(tester, LogicalKeyboardKey.arrowLeft, 12);
      expect(_cardFocused(tester, find.byType(TvChannelsCard)), isTrue);
      expect(_onScreen(tester, find.byType(TvChannelsCard)), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('без приложений: каналы, подсказка, магазин', (tester) async {
      await _pump(
        tester,
        CategoryRow(
          category: Category(name: ''),
          applications: const [],
          showTvChannels: true,
          showStore: true,
          showTitle: false,
        ),
      );

      final Finder channels = find.byType(TvChannelsCard);
      final Finder hint = find.text('Эта категория пуста.');
      final Finder store = find.byType(StoreCard);
      expect(channels, findsOneWidget);
      expect(hint, findsOneWidget);
      expect(store, findsOneWidget);
      expect(tester.getRect(channels).left, lessThan(tester.getRect(hint).left));
      expect(tester.getRect(hint).left, lessThan(tester.getRect(store).left));
      expect(_cardFocused(tester, channels), isTrue);
      expect(tester.takeException(), isNull);
    });

    for (final int height in [80, 90, 100, 110, 150]) {
      testWidgets('высота ряда $height — карточки помещаются, пульт доезжает до магазина', (tester) async {
        final List<App> apps = _apps(6);
        await _pump(
          tester,
          CategoryRow(
            category: Category.withApplications(name: 'Приложения', applications: apps, rowHeight: height),
            applications: apps,
            showTvChannels: true,
            showStore: true,
          ),
          apps: apps,
        );
        expect(tester.takeException(), isNull);
        await _press(tester, LogicalKeyboardKey.arrowRight, 9);
        expect(find.byType(StoreCard), findsOneWidget);
        expect(_cardFocused(tester, find.byType(StoreCard)), isTrue);
        expect(_onScreen(tester, find.byType(StoreCard)), isTrue);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('первая секция — сетка', () {
    for (final int columns in [4, 6, 8]) {
      testWidgets('$columns колонок: каналы в первой ячейке, магазин в последней', (tester) async {
        final List<App> apps = _apps(5);
        await _pump(
          tester,
          AppsGrid(
            category: Category.withApplications(
                name: 'Приложения', applications: apps, columnsCount: columns),
            applications: apps,
            showTvChannels: true,
            showStore: true,
          ),
          apps: apps,
        );

        final Finder channels = find.byType(TvChannelsCard);
        final Finder store = find.byType(StoreCard);
        expect(find.byType(AppCard), findsNWidgets(5));
        expect(tester.getTopLeft(channels).dx, 16);
        expect(_cardFocused(tester, channels), isTrue);

        // Порядок чтения: каналы — раньше любого приложения, магазин — позже.
        final Rect channelsRect = tester.getRect(channels);
        final Rect storeRect = tester.getRect(store);
        for (final Element card in find.byType(AppCard).evaluate()) {
          final Rect appRect = tester.getRect(find.byWidget(card.widget));
          final bool afterChannels =
              appRect.left > channelsRect.left || appRect.top > channelsRect.top;
          final bool beforeStore = appRect.left < storeRect.left || appRect.top < storeRect.top;
          expect(afterChannels, isTrue, reason: 'приложение стоит раньше «ТВ Каналов»');
          expect(beforeStore, isTrue, reason: 'приложение стоит позже магазина');
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('карточка «Магазин приложений»', () {
    Widget row() => CategoryRow(
          category: Category(name: ''),
          applications: const [],
          showTvChannels: true,
          showStore: true,
          showTitle: false,
        );

    testWidgets('RuStore установлен — открывается он', (tester) async {
      await _pump(tester, row());
      expect(find.text('RuStore'), findsOneWidget);
      await tester.tap(find.byType(StoreCard));
      await tester.pumpAndSettle();
      expect(_calls.where((call) => call.method == 'launchApp').single.arguments,
          'ru.vk.store.tv');
      expect(tester.takeException(), isNull);
    });

    testWidgets('два магазина — предлагает выбрать', (tester) async {
      await _pump(tester, row(),
          installed: {'ru.vk.store.tv', 'com.android.vending'});
      expect(find.text('RuStore, Google Play'), findsOneWidget);
      await tester.tap(find.byType(StoreCard));
      await tester.pumpAndSettle();
      expect(find.text('Какой магазин открыть?'), findsOneWidget);
      expect(_calls.where((call) => call.method == 'launchApp'), isEmpty);
      await tester.tap(find.text('Google Play'));
      await tester.pumpAndSettle();
      expect(_calls.where((call) => call.method == 'launchApp').single.arguments,
          'com.android.vending');
    });

    testWidgets('магазина нет — объясняет, как поставить', (tester) async {
      await _pump(tester, row(), installed: {});
      expect(find.text('RuStore не установлен'), findsOneWidget);
      await tester.tap(find.byType(StoreCard));
      await tester.pumpAndSettle();
      expect(find.text('Магазин приложений не установлен'), findsOneWidget);
      expect(find.textContaining('rustore.ru/help'), findsOneWidget);
      expect(_calls, isEmpty);
      await tester.tap(find.text('Понятно'));
      await tester.pumpAndSettle();
      expect(find.text('Магазин приложений не установлен'), findsNothing);
    });
  });

  testWidgets('Оптимизация: единый список, пульт доезжает до последнего приложения', (tester) async {
    final List<App> apps = _apps(12);
    await _pump(tester, const OptimizerScreen(), apps: apps, realAsync: true);
    await tester.pumpAndSettle();

    expect(find.text('Оптимизация'), findsOneWidget);
    expect(find.text('Свободно 11,2 ГБ из 29,8 ГБ'), findsOneWidget);
    expect(find.text('Кэш Дома TV'), findsOneWidget);
    expect(find.textContaining('…'), findsNothing, reason: 'все части загрузились');
    expect(find.text('477 МБ'), findsOneWidget);
    // Каталог кэша пуст, и у приложений без известного размера тоже 0 Б.
    expect(find.text('0 Б'), findsWidgets, reason: 'подсчёт кэша закончился');
    expect(tester.takeException(), isNull);
    // Отсортировано по размеру установки: первое приложение (500 МБ) выше второго (100 МБ).
    expect(tester.getTopLeft(find.text('Приложение 1')).dy,
        lessThan(tester.getTopLeft(find.text('Приложение 2')).dy));

    await _press(tester, LogicalKeyboardKey.arrowDown, 14);
    final Finder last = find.text('Приложение 12');
    expect(_onScreen(tester, last), isTrue, reason: 'ленивый список должен прокрутиться к фокусу');
  });

  testWidgets('Оптимизация: подсчёт кэша не отвечает — хранилище и приложения всё равно показаны', (tester) async {
    final List<App> apps = _apps(2);
    await _pump(tester, const OptimizerScreen(), apps: apps, cacheHang: true);
    await tester.pumpAndSettle();

    expect(find.text('Свободно 11,2 ГБ из 29,8 ГБ'), findsOneWidget);
    expect(find.text('95 МБ'), findsOneWidget);
    expect(find.text('…'), findsOneWidget); // только строка кэша
    expect(tester.takeException(), isNull);
  });

  group('камеры', () {
    testWidgets('пусто: подсказка, как подключить', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await _pump(tester, const CamerasScreen());
      await tester.pumpAndSettle();
      expect(find.text('Камер пока нет'), findsOneWidget);
      expect(find.text('Как подключить камеру?'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('в списке пароль скрыт', (tester) async {
      SharedPreferences.setMockInitialValues({
        'rtsp_cameras': jsonEncode([
          {'name': 'Двор', 'url': 'rtsp://admin:secret@192.168.1.50:554/stream1'},
        ]),
      });
      await _pump(tester, const CamerasScreen());
      await tester.pumpAndSettle();
      expect(find.text('Двор'), findsOneWidget);
      expect(find.textContaining('secret'), findsNothing);
      expect(find.textContaining('admin:••••@192.168.1.50'), findsOneWidget);
    });

    testWidgets('мастер: адрес собирается по данным камеры, пароль скрыт', (tester) async {
      await _pump(tester, const AddCameraScreen(number: 1));
      expect(find.text('Добавить камеру'), findsOneWidget);
      expect(find.text('Камера 1'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'IP-адрес камеры'), '192.168.1.50');
      await tester.enterText(find.widgetWithText(TextField, 'Логин'), 'admin');
      await tester.enterText(find.widgetWithText(TextField, 'Пароль'), 'secret');
      await tester.pumpAndSettle();
      expect(find.textContaining('rtsp://admin:••••@192.168.1.50:554/stream1'), findsOneWidget);
      // Само поле пароля хранит текст открыто (заполнено точками только на экране) —
      // проверяем, что пароль не показан ни в одном обычном тексте, включая превью адреса.
      expect(
          tester.widgetList<Text>(find.byType(Text)).where((text) => (text.data ?? '').contains('secret')),
          isEmpty);

      await tester.tap(find.text('Dahua'));
      await tester.pumpAndSettle();
      expect(find.textContaining('/cam/realmonitor?channel=1&subtype=0'), findsOneWidget);

      await tester.tap(find.text('Другая камера'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'RTSP-адрес камеры'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('справка: пульт доезжает до последнего раздела', (tester) async {
      await _pump(tester, const CameraHelpScreen());
      expect(find.text('Как подключить камеру'), findsOneWidget);
      await _press(tester, LogicalKeyboardKey.arrowDown, 8);
      final Finder last = find.text('Если не подключается');
      expect(last, findsOneWidget);
      expect(_onScreen(tester, last), isTrue);
      expect(tester.takeException(), isNull);
    });
  });
}
