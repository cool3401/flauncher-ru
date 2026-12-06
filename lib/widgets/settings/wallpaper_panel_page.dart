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

import 'package:flauncher/providers/wallpaper_service.dart';
import 'package:flauncher/widgets/settings/gradient_panel_page.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

class WallpaperPanelPage extends StatelessWidget {
  static const String routeName = "wallpaper_panel";

  @override
  Widget build(BuildContext context) {
    AppLocalizations localizations = AppLocalizations.of(context)!;

    return Column(
        children: [
          Text(localizations.wallpaper, style: Theme.of(context).textTheme.titleLarge),
          Divider(),
          Selector<WallpaperService, int?>(
            selector: (_, service) => service.darkMode,
            builder: (context, mode, _) => Column(
              children: [
                // Карусель: следующая картинка при каждой загрузке ТВ и каждые 6 часов.
                TextButton(
                  autofocus: true,
                  child: Row(
                    children: [
                      Icon(Icons.shuffle),
                      Container(width: 8),
                      Text("Тёмные обои — карусель", style: Theme.of(context).textTheme.bodyMedium),
                      Container(width: 16),
                      if (mode == WallpaperService.carouselMode)
                        Icon(Icons.check, color: Colors.lightGreen),
                    ],
                  ),
                  onPressed: () => context.read<WallpaperService>().setDarkMode(WallpaperService.carouselMode),
                ),
                // Галерея набора: выбрать конкретную картинку.
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (var i = 0; i < WallpaperService.darkPack.length; i++)
                        _WallpaperThumb(index: i, selected: mode == i),
                    ],
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            child: Row(
              children: [
                Icon(Icons.gradient),
                Container(width: 8),
                Text(localizations.gradient, style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
            onPressed: () => Navigator.of(context).pushNamed(GradientPanelPage.routeName),
          ),
          TextButton(
            child: Row(
              children: [
                Icon(Icons.insert_drive_file_outlined),
                Container(width: 8),
                Text(localizations.picture, style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
            onPressed: () async {
              try {
                await context.read<WallpaperService>().pickWallpaper();
              } on NoFileExplorerException {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    duration: Duration(seconds: 8),
                    content: Row(
                      children: [
                        Icon(Icons.error_outline, color: Colors.red),
                        SizedBox(width: 8),
                        Text(localizations.dialogTextNoFileExplorer)
                      ],
                    ),
                  ),
                );
              }
            },
          ),
        ],
      );
  }
}

/// Превью обоев из встроенного набора. Выбранная — с белой рамкой.
class _WallpaperThumb extends StatelessWidget {
  final int index;
  final bool selected;

  const _WallpaperThumb({required this.index, required this.selected});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => context.read<WallpaperService>().setDarkMode(index),
      borderRadius: BorderRadius.circular(8),
      focusColor: Colors.transparent,
      hoverColor: Colors.transparent,
      child: Container(
        width: 128,
        height: 72,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? Colors.white : Colors.white24,
            width: selected ? 3 : 1,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Image.asset(
            WallpaperService.darkPack[index],
            fit: BoxFit.cover,
          ),
        ),
      ),
    );
  }
}
