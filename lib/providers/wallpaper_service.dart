/*
 * FLauncher
 * Copyright (C) 2021  Étienne Fesser
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'dart:io';

import 'package:flauncher/flauncher_channel.dart';
import 'package:flauncher/gradients.dart';
import 'package:flauncher/providers/settings_service.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

class WallpaperService extends ChangeNotifier {
  final FLauncherChannel _fLauncherChannel;
  final SettingsService _settingsService;

  /// Встроенный набор тёмных обоев (assets/wallpapers). Карусель меняет
  /// картинку при загрузке ТВ и каждые 6 часов; включена по умолчанию.
  static const darkPack = [
    'assets/wallpapers/dark_1_deep_ocean.jpg',
    'assets/wallpapers/dark_2_aurora.jpg',
    'assets/wallpapers/dark_3_graphite.jpg',
    'assets/wallpapers/dark_4_plum_noir.jpg',
    'assets/wallpapers/dark_5_ember.jpg',
    'assets/wallpapers/dark_6_mountains.jpg',
  ];

  /// Значение darkWallpaperMode для карусели (минус один = «все по кругу»).
  static const carouselMode = -1;

  static const _carouselPeriodHours = 6;

  late File _wallpaperFile;

  ImageProvider? _wallpaper;

  ImageProvider?  get wallpaper     => _wallpaper;

  /// null = выключено (градиент), carouselMode = карусель, 0..N = фиксированная.
  int? get darkMode => _settingsService.darkWallpaperMode;

  FLauncherGradient get gradient => FLauncherGradients.all.firstWhere(
        (gradient) => gradient.uuid == _settingsService.gradientUuid,
        orElse: () => FLauncherGradients.greatWhale,
      );

  WallpaperService(this._fLauncherChannel, this._settingsService) :
    _wallpaper = null
  {
    _init();
  }

  Future<void> _init() async {
    final directory = await getApplicationDocumentsDirectory();
    _wallpaperFile = File("${directory.path}/wallpaper");
    if (await _wallpaperFile.exists()) {
      _wallpaper = FileImage(_wallpaperFile);
      notifyListeners();
    } else {
      await _applyDarkMode();
    }
  }

  Future<void> _applyDarkMode() async {
    final mode = darkMode;
    if (mode == null) {
      _wallpaper = null;
    } else if (mode == carouselMode) {
      _wallpaper = AssetImage(darkPack[await _rotatedIndex()]);
    } else {
      _wallpaper = AssetImage(darkPack[mode.clamp(0, darkPack.length - 1)]);
    }
    notifyListeners();
  }

  /// Выбор картинки карусели: следующая при новой загрузке ТВ или новом
  /// 6-часовом интервале, иначе — та же, что была.
  Future<int> _rotatedIndex() async {
    final bucket = DateTime.now().millisecondsSinceEpoch
        ~/ Duration.millisecondsPerHour ~/ _carouselPeriodHours;
    int? boot;
    try {
      boot = await _fLauncherChannel.getBootCount();
    } catch (_) {}
    final storedBucket = _settingsService.wallpaperRotBucket;
    final storedBoot = _settingsService.wallpaperRotBoot;
    var index = _settingsService.wallpaperRotIndex;
    if (storedBucket != bucket || (boot != null && boot != storedBoot)) {
      index = (index + 1) % darkPack.length;
      await _settingsService.setWallpaperRotIndex(index);
    }
    await _settingsService.setWallpaperRotBucket(bucket);
    if (boot != null) {
      await _settingsService.setWallpaperRotBoot(boot);
    }
    return index;
  }

  /// Задать режим тёмных обоев: карусель, фиксированная или выключить.
  Future<void> setDarkMode(int? mode) async {
    if (mode != null && await _wallpaperFile.exists()) {
      await _wallpaperFile.delete();
    }
    await _settingsService.setDarkWallpaperMode(mode);
    await _applyDarkMode();
  }

  Future<void> pickWallpaper() async {
    if (!await _fLauncherChannel.checkForGetContentAvailability()) {
      throw NoFileExplorerException();
    }

    final imagePicker = ImagePicker();
    final pickedFile = await imagePicker.pickImage(source: ImageSource.gallery);
    if (pickedFile != null) {
      Uint8List bytes = await pickedFile.readAsBytes();
      await _wallpaperFile.writeAsBytes(bytes);

      // Своя картинка перекрывает тёмные обои: выключаем режим.
      await _settingsService.setDarkWallpaperMode(null);
      _wallpaper = MemoryImage(bytes);
      notifyListeners();
    }
  }

  Future<void> setGradient(FLauncherGradient fLauncherGradient) async {
    if (await _wallpaperFile.exists()) {
      await _wallpaperFile.delete();
    }

    await _settingsService.setGradientUuid(fLauncherGradient.uuid);
    await _settingsService.setDarkWallpaperMode(null);
    _wallpaper = null;
    notifyListeners();
  }
}

class NoFileExplorerException implements Exception {}
