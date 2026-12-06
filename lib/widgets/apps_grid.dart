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

import 'dart:math';

import 'package:flauncher/providers/apps_service.dart';
import 'package:flauncher/widgets/app_card.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app.dart';
import '../models/category.dart';
import '../providers/settings_service.dart';
import 'category_container_common.dart';
import 'iptv_screen.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

/// Виртуальная карточка «ТВ Каналы» в сетке приложений.
/// Тёмная непрозрачная — читается на любом фоне.
/// Фокус держит сам InkWell (autofocus + onFocusChange): внешний Focus
/// перехватывал первичный фокус, и клавиша ОК на пульте не активировала
/// карточку.
class TvChannelsCard extends StatefulWidget {
  final bool autofocus;

  const TvChannelsCard({super.key, required this.autofocus});

  @override
  State<TvChannelsCard> createState() => _TvChannelsCardState();
}

class _TvChannelsCardState extends State<TvChannelsCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    return InkWell(
      autofocus: widget.autofocus,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const IptvScreen()),
      ),
      // Дизайн-гейт: выбор показывается только рамкой, цвет не меняется.
      focusColor: Colors.transparent,
      hoverColor: Colors.transparent,
      onFocusChange: (f) => setState(() => _focused = f),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.62),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _focused ? Colors.white : Colors.white24,
            width: _focused ? 2.5 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.live_tv, color: Color(0xFF7FC4FF), size: 44),
            const SizedBox(height: 10),
            Text(loc.tvChannels,
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(loc.freeIptv,
                style: TextStyle(
                    color: Colors.white.withOpacity(0.65), fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class AppsGrid extends StatelessWidget
{
  final Category category;
  final List<App> applications;

  AppsGrid({
    Key? key,
    required this.category,
    required this.applications,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    Widget categoryContent;
    if (applications.isEmpty) {
      categoryContent = categoryContainerEmptyState(context);
    }
    else {
      categoryContent = GridView.custom(
        primary: false,
        shrinkWrap: true,
        gridDelegate: _buildSliverGridDelegate(),
        padding: EdgeInsets.all(16),
        childrenDelegate: SliverChildBuilderDelegate(
          childCount: applications.length + 1,
          findChildIndexCallback: _findChildIndex,
          (context, index) {
            if (index == 0) {
              return TvChannelsCard(autofocus: true);
            }
            final appIndex = index - 1;
            return AppCard(
                key: Key(applications[appIndex].packageName),
                category: category,
                application: applications[appIndex],
                autofocus: false,
                onMove: (direction) => _onMove(context, direction, appIndex),
                onMoveEnd: () => _saveOrder(context)
            );
          }
        )
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Selector<SettingsService, bool>(
          selector: (context, service) => service.showCategoryTitles,
          builder: (context, showCategoriesTitle, _) {
            if (showCategoriesTitle) {
              return Padding(
                padding: const EdgeInsets.only(left: 16, bottom: 8),
                child: Text(category.name,
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge!
                      .copyWith(shadows: [const Shadow(color: Colors.black54, offset: Offset(1, 1), blurRadius: 8)])
                ),
              );
            }

            return SizedBox.shrink();
          }
        ),
        categoryContent
      ],
    );
  }

  int _findChildIndex(Key key) =>
      applications.indexWhere((app) => app.packageName == (key as ValueKey<String>).value);

  void _onMove(BuildContext context, AxisDirection direction, int index) {
    final currentRow = (index / category.columnsCount).floor();
    final totalRows = ((applications.length - 1) / category.columnsCount).floor();

    int? newIndex;
    switch (direction) {
      case AxisDirection.up:
        if (currentRow > 0) {
          newIndex = index - category.columnsCount;
        }
        break;
      case AxisDirection.right:
        if (index < applications.length - 1) {
          newIndex = index + 1;
        }
        break;
      case AxisDirection.down:
        if (currentRow < totalRows) {
          newIndex = min(index + category.columnsCount, applications.length - 1);
        }
        break;
      case AxisDirection.left:
        if (index > 0) {
          newIndex = index - 1;
        }
        break;
    }
    if (newIndex != null) {
      final appsService = context.read<AppsService>();
      appsService.reorderApplication(category, index, newIndex);
    }
  }

  void _saveOrder(BuildContext context) {
    final appsService = context.read<AppsService>();
    appsService.saveApplicationOrderInCategory(category);
  }

  SliverGridDelegate _buildSliverGridDelegate() => SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: category.columnsCount,
        childAspectRatio: 16 / 9,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
      );

}
