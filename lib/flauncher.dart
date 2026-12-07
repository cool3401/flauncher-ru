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


import 'package:flauncher/custom_traversal_policy.dart';
import 'package:flauncher/providers/apps_service.dart';
import 'package:flauncher/providers/launcher_state.dart';
import 'package:flauncher/providers/wallpaper_service.dart';
import 'package:flauncher/widgets/apps_grid.dart';
import 'package:flauncher/widgets/cameras_screen.dart';
import 'package:flauncher/widgets/optimizer_screen.dart';
import 'package:flauncher/widgets/weather_card.dart';
import 'package:flauncher/widgets/pro_screen.dart';
import 'package:flauncher/widgets/category_row.dart';
import 'package:flauncher/widgets/launcher_alternative_view.dart';
import 'package:flauncher/widgets/focus_aware_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

import 'models/category.dart';

class FLauncher extends StatelessWidget {
  const FLauncher();

  @override
  Widget build(BuildContext context) => FocusTraversalGroup(
    policy: RowByRowTraversalPolicy(),
    child: Stack(
      children: [
        Consumer<WallpaperService>(
          builder: (_, wallpaperService, __) => _wallpaper(context, wallpaperService)
        ),
        Consumer<LauncherState>(
          builder: (_, state, child) => Visibility(
            child: child!,
            replacement: const Center(
              child: AlternativeLauncherView()
            ),
            visible: state.launcherVisible
          ),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: FocusAwareAppBar(),
            body: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _iptvRow(context),
                  Expanded(
                    child: Consumer<AppsService>(
                      builder: (context, appsService, _) {
                        if (appsService.initialized) {
                          return SingleChildScrollView(child: _sections(appsService.launcherSections));
                        }
                        else {
                          return _emptyState(context);
                        }
                      }
                    )
                  ),
                ],
              )
            )
          )
        )
      ]
    )
  );

  Widget _iptvRow(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        const WeatherCard(),
        const Spacer(),
        _shortcutCard(
          context: context,
          icon: Icons.cleaning_services,
          title: 'Оптимизация',
          subtitle: 'Место и приложения',
          screen: const OptimizerScreen(),
        ),
        const SizedBox(width: 16),
        _shortcutCard(
          context: context,
          icon: Icons.videocam_outlined,
          title: 'Камеры',
          subtitle: 'Видеонаблюдение RTSP',
          screen: const CamerasScreen(),
        ),
        const SizedBox(width: 16),
        _shortcutCard(
          context: context,
          icon: Icons.workspace_premium,
          title: 'Дома TV Pro',
          subtitle: 'Больше возможностей',
          screen: const ProScreen(),
        ),
      ],
    ),
  );

  Widget _shortcutCard({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget screen,
  }) => SizedBox(
    // Три карточки + погода должны влезать в 960dp (1920px, density 2.0).
    width: 220,
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: _ShortcutCardBody(
        icon: icon,
        title: title,
        subtitle: subtitle,
        screen: screen,
      ),
    ),
  );

  /// Карточки «ТВ Каналы» и «Магазин приложений» живут в первой
  /// секции-категории (ряд или сетка): каналы — первой, магазин — последним.
  /// Если пользователь удалил все секции — показываем их отдельным рядом:
  /// каналы не могут пропасть с главного экрана.
  Widget _sections(List<LauncherSection> sections) {
    Category? firstCategory;
    for (final section in sections) {
      if (section is Category) {
        firstCategory = section;
        break;
      }
    }

    if (firstCategory == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: CategoryRow(
          category: Category(name: ''),
          applications: const [],
          showTvChannels: true,
          showStore: true,
          showTitle: false,
        ),
      );
    }

    return Column(
      children: sections.map((section) {
        final Key sectionKey = Key(section.id.toString());
        final Widget categoryWidget;

        if (section is LauncherSpacer) {
          return SizedBox(key: sectionKey, height: section.height.toDouble());
        }

        Category category = section as Category;
        final bool isFirstCategory = identical(category, firstCategory);
        switch (category.type) {
          case CategoryType.row:
            categoryWidget = CategoryRow(
                key: sectionKey,
                category: category,
                applications: category.applications,
                showTvChannels: isFirstCategory,
                showStore: isFirstCategory
            );
          case CategoryType.grid:
            categoryWidget = AppsGrid(
                key: sectionKey,
                category: category,
                applications: category.applications,
                showTvChannels: isFirstCategory,
                showStore: isFirstCategory
            );
        }

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: categoryWidget
        );
      }).toList(),
    );
  }

  Widget _wallpaper(BuildContext context, WallpaperService wallpaperService) {
    // Тёмный скрим сверху и снизу — контент читается на любом фоне.
    final scrim = DecoratedBox(
      key: const Key("backgroundScrim"),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.0, 0.18, 0.55, 0.85, 1.0],
          colors: [
            Colors.black.withOpacity(0.55),
            Colors.black.withOpacity(0.18),
            Colors.black.withOpacity(0.10),
            Colors.black.withOpacity(0.30),
            Colors.black.withOpacity(0.55),
          ],
        ),
      ),
    );
    if (wallpaperService.wallpaper != null) {
      final physicalSize = MediaQuery.sizeOf(context);
      return Stack(
        fit: StackFit.expand,
        children: [
          Image(
            image: wallpaperService.wallpaper!,
            key: const Key("background"),
            fit: BoxFit.cover,
            height: physicalSize.height,
            width: physicalSize.width
          ),
          scrim
        ],
      );
    }
    else {
      return Container(key: const Key("background"), decoration: BoxDecoration(gradient: wallpaperService.gradient.gradient));
    }
  }

  Widget _emptyState(BuildContext context) {
    AppLocalizations localizations = AppLocalizations.of(context)!;

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(localizations.loading, style: Theme.of(context).textTheme.titleLarge),
        ],
      ),
    );
  }
}

/// Тело карточки-ярлыка (Оптимизация / Камеры / Pro). Фокус держит сам
/// InkWell — иначе клавиша ОК на пульте не активирует карточку.
class _ShortcutCardBody extends StatefulWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget screen;

  const _ShortcutCardBody({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.screen,
  });

  @override
  State<_ShortcutCardBody> createState() => _ShortcutCardBodyState();
}

class _ShortcutCardBodyState extends State<_ShortcutCardBody> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      autofocus: false,
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => widget.screen)
        );
      },
      // Дизайн-гейт: выбор показывается только рамкой, цвет не меняется.
      focusColor: Colors.transparent,
      hoverColor: Colors.transparent,
      onFocusChange: (f) => setState(() => _focused = f),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.62),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: _focused ? Colors.white : Colors.white24,
            width: _focused ? 2.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(widget.icon, color: const Color(0xFFFFD54F), size: 34),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(widget.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
