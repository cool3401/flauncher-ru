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

import 'package:flauncher/providers/apps_service.dart';
import 'package:flauncher/widgets/app_card.dart';
import 'package:flauncher/widgets/apps_grid.dart';
import 'package:flauncher/widgets/category_container_common.dart';
import 'package:flauncher/widgets/store_card.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app.dart';
import '../models/category.dart';
import '../providers/settings_service.dart';

class CategoryRow extends StatelessWidget
{
  final Category category;
  final List<App> applications;

  /// Первая карточка — «ТВ Каналы» (только у первой секции экрана): секция
  /// может быть рядом, а не сеткой, и каналы не должны от этого пропадать.
  final bool showTvChannels;

  /// Последняя карточка — «Магазин приложений» (только у первой секции).
  final bool showStore;

  /// Заголовок секции; выключен у служебного ряда, который остаётся, когда
  /// пользователь удалил все секции.
  final bool showTitle;

  CategoryRow({
    Key? key,
    required this.category,
    required this.applications,
    this.showTvChannels = false,
    this.showStore = false,
    this.showTitle = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    Widget categoryContent;
    final bool empty = applications.isEmpty;
    if (empty && !showTvChannels) {
      categoryContent = categoryContainerEmptyState(context);
    }
    else {
      // В первой секции служебные карточки видны всегда: каналы — первыми,
      // магазин — последним. Когда приложений нет, между ними встаёт
      // подсказка про пустую категорию.
      final int appOffset = showTvChannels ? 1 : 0;
      final int tailOffset = showStore ? 1 : 0;
      final bool showEmptyHint = empty && showTvChannels;
      categoryContent = SizedBox(
        height: category.rowHeight.toDouble(),
        child: ListView.custom(
          padding: const EdgeInsets.all(8),
          scrollDirection: Axis.horizontal,
          childrenDelegate: SliverChildBuilderDelegate(
            childCount: applications.length + appOffset + tailOffset + (showEmptyHint ? 1 : 0),
            findChildIndexCallback: _findChildIndex,
            (context, index) {
              if (showTvChannels && index == 0) {
                return const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: TvChannelsCard(autofocus: true),
                  ),
                );
              }
              final int tailIndex = index - appOffset - applications.length;
              if (tailIndex < 0) {
                final appIndex = index - appOffset;
                return Padding(
                  key: Key(applications[appIndex].packageName),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: AppCard(
                    category: category,
                    application: applications[appIndex],
                    // Первичный фокус — у «ТВ Каналов», когда они есть.
                    autofocus: appIndex == 0 && !showTvChannels,
                    onMove: (direction) => _onMove(context, direction, appIndex),
                    onMoveEnd: () => _onMoveEnd(context)
                  )
                );
              }
              if (showEmptyHint && tailIndex == 0) {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: categoryEmptyHintCard(context),
                  ),
                );
              }
              return const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: StoreCard(),
                ),
              );
            }
          )
        )
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showTitle)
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

  int? _findChildIndex(Key key) {
    final int appIndex = applications.indexWhere((app) => app.packageName == (key as ValueKey<String>).value);
    if (appIndex < 0) {
      return null;
    }
    return appIndex + (showTvChannels ? 1 : 0);
  }

  void _onMove(BuildContext context, AxisDirection direction, int index) {
    int newIndex = 0;

    if (direction == AxisDirection.right && index < applications.length - 1) {
      newIndex = index + 1;
    } else if (direction == AxisDirection.left && index > 0) {
      newIndex = index - 1;
    } else {
      return;
    }

    final appsService = context.read<AppsService>();
    appsService.reorderApplication(category, index, newIndex);
  }

  void _onMoveEnd(BuildContext context) {
    final appsService = context.read<AppsService>();
    appsService.saveApplicationOrderInCategory(category);
  }
}
