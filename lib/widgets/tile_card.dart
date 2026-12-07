import 'package:flutter/material.dart';

/// Карточка-плитка 16:9 для ряда или сетки приложений: тёмная непрозрачная,
/// читается на любом фоне. Фокус — только белая рамка, заливка не меняется
/// (дизайн-гейт). Фокус держит сам InkWell: внешний Focus перехватывал
/// первичный фокус, и клавиша ОК на пульте не активировала карточку.
/// Общая для «ТВ Каналов» и «Магазина приложений».
class TileCard extends StatefulWidget {
  final bool autofocus;
  final IconData icon;
  final Color iconColor;
  final String title;

  /// Короткий вариант заголовка для низких ячеек, где полный не читается.
  final String shortTitle;
  final String subtitle;
  final VoidCallback onTap;

  const TileCard({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.shortTitle,
    required this.subtitle,
    required this.onTap,
    this.autofocus = false,
  });

  @override
  State<TileCard> createState() => _TileCardState();
}

class _TileCardState extends State<TileCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      autofocus: widget.autofocus,
      onTap: widget.onTap,
      // Дизайн-гейт: выбор показывается только рамкой, цвет не меняется.
      focusColor: Colors.transparent,
      hoverColor: Colors.transparent,
      onFocusChange: (focused) {
        setState(() => _focused = focused);
        // Ряд и сетка прокручиваются: сфокусированная карточка не должна
        // оставаться за краем экрана.
        if (focused) {
          Scrollable.ensureVisible(context,
              alignment: 0.5,
              curve: Curves.easeInOut,
              duration: const Duration(milliseconds: 100));
        }
      },
      borderRadius: BorderRadius.circular(12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.62),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _focused ? Colors.white : Colors.white24,
                width: _focused ? 2.5 : 1,
              ),
            ),
            child: _content(constraints.maxHeight),
          );
        },
      ),
    );
  }

  /// Раскладка подстраивается под высоту ячейки: в ряду по умолчанию карточки
  /// 94dp, в сетке на 6 колонков — 79dp, а минимальная высота ряда (80)
  /// и узкие сетки дают меньше 72dp — там содержимое идёт в строку.
  Widget _content(double maxHeight) {
    if (maxHeight < 72) {
      return Row(
        children: [
          Icon(widget.icon, color: widget.iconColor, size: 24),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _title(widget.shortTitle, 12),
                const SizedBox(height: 1),
                _subtitle(9),
              ],
            ),
          ),
        ],
      );
    }

    // Строка текста в теме в 1,43 раза выше кегля: крупная раскладка занимает
    // 73dp и влезает только от 83dp, поэтому порог поднят до 90dp.
    final bool roomy = maxHeight >= 90;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(widget.icon, color: widget.iconColor, size: roomy ? 34 : 26),
        SizedBox(height: roomy ? 5 : 3),
        _title(widget.title, roomy ? 15 : 13),
        const SizedBox(height: 2),
        _subtitle(roomy ? 11.5 : 10),
      ],
    );
  }

  /// Заголовок сжимается, а не обрезается: «Магазин приложений» при полном
  /// кегле не влезает в плитку сетки.
  Widget _title(String text, double fontSize) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          text,
          maxLines: 1,
          style: TextStyle(
              color: Colors.white,
              fontSize: fontSize,
              height: 1.2,
              fontWeight: FontWeight.bold),
        ),
      );

  Widget _subtitle(double fontSize) => Text(
        widget.subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
            color: Colors.white.withOpacity(0.65), fontSize: fontSize, height: 1.2),
      );
}
