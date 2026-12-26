import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../library/listening_dates.dart';
import 'design_icon.dart';
import 'design_tokens.dart';
import 'ui_language.dart';
import 'vivid.dart';
import 'vivid_dialog.dart';

/// A period chosen by its name or, with `custom`, by its days.
typedef PeriodChoice = ({String id, DaySpan? days});

/// The ready periods, by id.
Map<String, String> readyPeriods(BuildContext context, {bool all = true}) => {
  '7': uiFormat(context, 'Últimos 7 dias', 'Last 7 days'),
  '30': uiFormat(context, 'Últimos 30 dias', 'Last 30 days'),
  '90': uiFormat(context, 'Últimos 90 dias', 'Last 90 days'),
  '180': uiFormat(context, 'Últimos 180 dias', 'Last 180 days'),
  '365': uiFormat(context, 'Últimos 365 dias', 'Last 365 days'),
  'month': uiFormat(context, 'Este mês', 'This month'),
  'last_month': uiFormat(context, 'Mês passado', 'Last month'),
  'year': uiFormat(context, 'Este ano', 'This year'),
  'last_year': uiFormat(context, 'Ano passado', 'Last year'),
  if (all) 'all': uiFormat(context, 'Todo o período', 'All time'),
};

bool _english(BuildContext context) => uiFormat(context, 'pt', 'en') == 'en';

/// What the closed button says.
String periodLabel(BuildContext context, PeriodChoice choice) =>
    readyPeriods(context)[choice.id] ??
    (choice.days == null
        ? ''
        : spanName(choice.days!, english: _english(context)));

/// The period of the statistics; the panel opens under it, over the page.
class PeriodButton extends StatelessWidget {
  const PeriodButton({
    super.key,
    required this.value,
    required this.onChanged,
    this.first,
    this.all = true,
    this.now,
  });
  final PeriodChoice value;

  /// Null while there is nothing to choose.
  final ValueChanged<PeriodChoice>? onChanged;

  /// The first day there can be something; asked for when the panel opens.
  final Future<DateTime> Function()? first;

  /// Whether the source can tell everything at once.
  final bool all;
  final DateTime? now;

  Future<void> open(BuildContext context) async {
    final start =
        await first?.call().catchError((Object _) => DateTime(1970)) ??
        DateTime(1970);
    if (!context.mounted) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    if (!navigator.mounted) return;
    final themes = InheritedTheme.capture(from: context, to: navigator.context);
    final box = context.findRenderObject()! as RenderBox;
    final over = navigator.overlay!.context.findRenderObject()! as RenderBox;
    final from = box.localToGlobal(Offset.zero, ancestor: over) & box.size;
    final chosen = await navigator.push(
      _PanelRoute(
        from: from,
        label: MaterialLocalizations.of(context).modalBarrierDismissLabel,
        builder: (context) => themes.wrap(
          PeriodPanel(value: value, first: start, all: all, now: now),
        ),
      ),
    );
    if (chosen != null) onChanged?.call(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    return Semantics(
      button: true,
      label: uiFormat(context, 'Período', 'Period'),
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.fromLTRB(18, 0, 14, 0),
          shape: const StadiumBorder(),
          backgroundColor: theme.cardColor,
          foregroundColor: colors.onSurface,
          side: BorderSide(color: colors.outlineVariant),
        ),
        onPressed: onChanged == null ? null : () => open(context),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MtIcon(Icons.calendar_month, size: 18),
            const SizedBox(width: 9),
            Flexible(
              child: Text(
                periodLabel(context, value),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 9),
            const MtIcon(Icons.expand_more, size: 18),
          ],
        ),
      ),
    );
  }
}

/// Under the button, as far as the window allows.
class _PanelRoute extends PopupRoute<PeriodChoice> {
  _PanelRoute({required this.from, required this.label, required this.builder});
  final Rect from;
  final String label;
  final WidgetBuilder builder;

  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  String get barrierLabel => label;
  @override
  Duration get transitionDuration => const Duration(milliseconds: 140);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => SafeArea(
    child: CustomSingleChildLayout(
      delegate: _Under(from),
      child: Builder(builder: builder),
    ),
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => MediaQuery.disableAnimationsOf(context)
      ? child
      : FadeTransition(opacity: animation, child: child);
}

class _Under extends SingleChildLayoutDelegate {
  const _Under(this.from);
  final Rect from;
  static const margin = 16.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints box) => BoxConstraints(
    maxWidth: math.max(0, box.maxWidth - 2 * margin),
    maxHeight: math.max(0, box.maxHeight - 2 * margin),
  );

  @override
  Offset getPositionForChild(Size size, Size child) => Offset(
    from.left.clamp(
      margin,
      math.max(margin, size.width - child.width - margin),
    ),
    (from.bottom + 8).clamp(
      margin,
      math.max(margin, size.height - child.height - margin),
    ),
  );

  @override
  bool shouldRelayout(_Under old) => old.from != from;
}

/// Ready periods on one side; days, months and years on the other.
class PeriodPanel extends StatefulWidget {
  const PeriodPanel({
    super.key,
    required this.value,
    required this.first,
    this.all = true,
    this.now,
  });
  final PeriodChoice value;
  final DateTime first;
  final bool all;
  final DateTime? now;
  @override
  State<PeriodPanel> createState() => _PeriodPanelState();
}

class _PeriodPanelState extends State<PeriodPanel> {
  late final DateTime today = dayOf(widget.now ?? DateTime.now());
  late final DateTime first = widget.first.isAfter(today)
      ? today
      : dayOf(widget.first);

  /// The ends chosen; without [to], the second one is still to come.
  DateTime? from, to, over;
  bool months = false;

  /// The month on the left, counted from the year zero.
  late int month;
  late int year;
  final fromText = TextEditingController(), toText = TextEditingController();
  final fromFocus = FocusNode(), toFocus = FocusNode();
  bool fromWrong = false, toWrong = false;

  /// Two months fit side by side.
  bool wide = true;
  bool get english => _english(context);
  static int _count(DateTime day) => day.year * 12 + day.month - 1;

  @override
  void initState() {
    super.initState();
    final span =
        widget.value.days ??
        spanOf(widget.value.id, today) ??
        (from: first, to: today);
    final seen = within(span, first, today) ?? (from: today, to: today);
    from = seen.from;
    to = seen.to;
    // From its beginning when it fits in two months.
    month = _count(seen.to) - _count(seen.from) < 2
        ? _count(seen.from)
        : _count(seen.to);
    year = seen.to.year;
    fromFocus.addListener(_left);
    toFocus.addListener(_left);
  }

  bool _ready = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    _write();
  }

  @override
  void dispose() {
    fromFocus.dispose();
    toFocus.dispose();
    fromText.dispose();
    toText.dispose();
    super.dispose();
  }

  /// The fields say again the days chosen.
  void _write() {
    fromText.text = from == null ? '' : typedDay(from!, english: english);
    toText.text = to == null ? '' : typedDay(to!, english: english);
    fromWrong = toWrong = false;
  }

  /// Something unfinished in a field goes back to the day it had.
  void _left() {
    if (!mounted || fromFocus.hasFocus || toFocus.hasFocus) return;
    if (fromWrong || toWrong) setState(_write);
  }

  /// The month on the left so that [day] shows, today with the month before.
  void _show(DateTime day) {
    year = day.year;
    month = _count(day);
  }

  int get _firstMonth => _count(first);
  int get _lastMonth =>
      math.max(_firstMonth, _count(today) - (wide ? 1 : 0));

  bool allowed(DateTime day) => !day.isBefore(first) && !day.isAfter(today);

  void pick(DateTime day) => setState(() {
    if (from == null || to != null) {
      from = day;
      to = null;
    } else if (day.isBefore(from!)) {
      to = from;
      from = day;
    } else {
      to = day;
    }
    over = null;
    _write();
  });

  void typed(String text, {required bool start}) => setState(() {
    final day = readDay(text, english: english);
    final other = start ? to : from;
    final good =
        day != null &&
        allowed(day) &&
        (other == null || (start ? !day.isAfter(other) : !day.isBefore(other)));
    if (start) {
      fromWrong = !good;
      if (good) from = day;
    } else {
      toWrong = !good;
      if (good) to = day;
    }
    if (good) {
      months = false;
      over = null;
      _show(day);
    }
  });

  void mark(DaySpan span) {
    final seen = within(span, first, today);
    if (seen == null) return;
    setState(() {
      from = seen.from;
      to = seen.to;
      over = null;
      months = false;
      _show(seen.from);
      _write();
    });
  }

  void apply() {
    if (from == null || to == null || fromWrong || toWrong) return;
    Navigator.pop<PeriodChoice>(context, (
      id: 'custom',
      days: (from: from!, to: to!),
    ));
  }

  @override
  Widget build(BuildContext context) => DialogScope(
    builder: (context) {
      final theme = Theme.of(context), colors = theme.colorScheme;
      return Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: uiFormat(context, 'Período das estatísticas', 'Period of the statistics'),
        child: Material(
          key: const ValueKey('period.panel'),
          color: theme.cardColor,
          elevation: 12,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              wide = box.maxWidth >= 800 * letterGrowth(context);
              return SizedBox(
                width: math.min(
                  box.maxWidth,
                  wide ? 824 * letterGrowth(context) : 408,
                ),
                child: SingleChildScrollView(
                  child: wide ? _wide(context) : _narrow(context),
                ),
              );
            },
          ),
        ),
      );
    },
  );

  Widget _wide(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: 182 * letterGrowth(context),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
          decoration: BoxDecoration(
            border: Border(
              right: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: _shortcuts(context, outlined: false),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                _fields(context),
                months ? _months(context) : _days(context),
                _end(context),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _narrow(BuildContext context) => Padding(
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        LayoutBuilder(
          builder: (context, box) => Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final item in _shortcuts(context, outlined: true))
                SizedBox(width: (box.maxWidth - 6) / 2 - .1, child: item),
            ],
          ),
        ),
        _fields(context),
        months ? _months(context) : _days(context),
        _end(context),
      ],
    ),
  );

  List<Widget> _shortcuts(BuildContext context, {required bool outlined}) {
    final colors = Theme.of(context).colorScheme;
    return [
      for (final item in readyPeriods(context, all: widget.all).entries)
        Semantics(
          selected: widget.value.id == item.key,
          child: TextButton(
            key: ValueKey('period.ready.${item.key}'),
            autofocus: widget.value.id == item.key,
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              alignment: Alignment.centerLeft,
              shape: const StadiumBorder(),
              backgroundColor: widget.value.id == item.key
                  ? colors.onSurface
                  : Colors.transparent,
              foregroundColor: widget.value.id == item.key
                  ? colors.surface
                  : colors.onSurface,
              side: outlined
                  ? BorderSide(color: colors.outlineVariant)
                  : BorderSide.none,
            ),
            onPressed: () => Navigator.pop<PeriodChoice>(context, (
              id: item.key,
              days: null,
            )),
            child: Text(
              item.value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: widget.value.id == item.key
                    ? FontWeight.w600
                    : FontWeight.w500,
              ),
            ),
          ),
        ),
    ];
  }

  Widget _fields(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget field(
      String label,
      TextEditingController text,
      FocusNode focus,
      bool start,
      bool wrong,
    ) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 5),
          Semantics(
            label: label,
            child: TextField(
              key: ValueKey(start ? 'period.from' : 'period.to'),
              controller: text,
              focusNode: focus,
              keyboardType: TextInputType.datetime,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[\d/.\-]')),
                LengthLimitingTextInputFormatter(10),
              ],
              onChanged: (value) => typed(value, start: start),
              onSubmitted: (_) => apply(),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
              decoration: InputDecoration(
                isDense: true,
                hintText: uiFormat(context, 'dd/mm/aaaa', 'mm/dd/yyyy'),
                enabledBorder: wrong
                    ? OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide(color: colors.error, width: 2),
                      )
                    : null,
                focusedBorder: wrong
                    ? OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide(color: colors.error, width: 2),
                      )
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
    return Row(
      spacing: 12,
      children: [
        field(
          uiFormat(context, 'De', 'From'),
          fromText,
          fromFocus,
          true,
          fromWrong,
        ),
        field(uiFormat(context, 'Até', 'To'), toText, toFocus, false, toWrong),
      ],
    );
  }

  Widget _days(BuildContext context) {
    final here = month.clamp(_firstMonth, _lastMonth);
    Widget arrow(bool forward) {
      final can = forward ? here < _lastMonth : here > _firstMonth;
      return IconButton(
        key: ValueKey(forward ? 'period.next' : 'period.previous'),
        tooltip: forward
            ? uiFormat(context, 'Próximo mês', 'Next month')
            : uiFormat(context, 'Mês anterior', 'Previous month'),
        style: IconButton.styleFrom(minimumSize: const Size.square(40)),
        onPressed: can
            ? () => setState(() => month = here + (forward ? 1 : -1))
            : null,
        icon: MtIcon(
          forward ? Icons.chevron_right : Icons.chevron_left,
          size: 20,
        ),
      );
    }

    return Stack(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _month(context, here)),
            if (wide) ...[
              const SizedBox(width: 32),
              Expanded(
                child: here < _count(today)
                    ? _month(context, here + 1)
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
        Positioned(left: 0, top: 0, child: arrow(false)),
        Positioned(right: 0, top: 0, child: arrow(true)),
      ],
    );
  }

  Widget _month(BuildContext context, int count) {
    final colors = Theme.of(context).colorScheme;
    final words = MaterialLocalizations.of(context);
    final shown = DateTime(count ~/ 12, count % 12 + 1);
    final length = DateTime(shown.year, shown.month + 1, 0).day;
    final empty =
        (shown.weekday % 7 - words.firstDayOfWeekIndex + 7) % 7;
    final end = to ?? over;
    DateTime? low = from, high = end ?? from;
    if (low != null && high!.isBefore(low)) (low, high) = (high, low);
    final band = Color.alphaBlend(
      colors.primary.withValues(alpha: .24),
      Theme.of(context).cardColor,
    );
    final growth = letterGrowth(context);
    Widget day(int cell) {
      final number = cell - empty + 1;
      if (number < 1 || number > length) return const SizedBox.shrink();
      final date = DateTime(shown.year, shown.month, number);
      final can = allowed(date);
      final inside =
          low != null && !date.isBefore(low) && !date.isAfter(high!);
      final tip = date == from || date == to;
      final many = low != high;
      final startsRow = date == low || cell % 7 == 0 || number == 1;
      final endsRow = date == high || cell % 7 == 6 || number == length;
      final ink = tip
          ? onAccentColor(colors.primary)
          : can
          ? colors.onSurface
          : colors.onSurface.withValues(alpha: .38);
      return DecoratedBox(
        decoration: BoxDecoration(
          color: inside && many ? band : null,
          borderRadius: BorderRadius.horizontal(
            left: startsRow ? const Radius.circular(20) : Radius.zero,
            right: endsRow ? const Radius.circular(20) : Radius.zero,
          ),
        ),
        child: Center(
          child: Semantics(
            button: true,
            enabled: can,
            selected: tip,
            label: dayName(date, english: english),
            excludeSemantics: true,
            onTap: can ? () => pick(date) : null,
            child: Material(
              type: tip ? MaterialType.circle : MaterialType.transparency,
              color: tip ? colors.primary : null,
              child: InkWell(
                key: ValueKey(
                  'period.day.${date.year}-${date.month}-${date.day}',
                ),
                customBorder: const CircleBorder(),
                onTap: can ? () => pick(date) : null,
                onHover: (inside) {
                  if (inside && from != null && to == null && over != date) {
                    setState(() => over = date);
                  }
                },
                child: Container(
                  width: 40 * growth,
                  height: 40 * growth,
                  alignment: Alignment.center,
                  decoration: date == today && !tip
                      ? BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: colors.onSurfaceVariant,
                            width: 2,
                          ),
                        )
                      : null,
                  child: Text(
                    '$number',
                    style: TextStyle(
                      fontSize: 14,
                      height: 1,
                      fontWeight: tip || date == today
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget row(List<Widget> cells) =>
        Row(children: [for (final c in cells) Expanded(child: c)]);
    return Column(
      children: [
        // The arrows are at the sides.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: TextButton(
            key: ValueKey('period.month.${shown.year}-${shown.month}'),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
              foregroundColor: colors.onSurface,
              side: BorderSide.none,
            ),
            onPressed: () => setState(() {
              months = true;
              year = shown.year;
            }),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    '${monthName(shown.month, english: english)} ${shown.year}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: displayStyle(
                      18,
                      color: colors.onSurface,
                      height: 1.2,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const MtIcon(Icons.expand_more, size: 16),
              ],
            ),
          ),
        ),
        ExcludeSemantics(
          child: SizedBox(
            height: 32 * growth,
            child: row([
              for (var i = 0; i < 7; i++)
                Center(
                  child: Text(
                    words.narrowWeekdays[(i + words.firstDayOfWeekIndex) % 7],
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
            ]),
          ),
        ),
        for (var week = 0; week < 6; week++)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: SizedBox(
              height: 40 * growth,
              child: row([for (var i = 0; i < 7; i++) day(week * 7 + i)]),
            ),
          ),
      ],
    );
  }

  Widget _months(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final chosen = from == null || to == null ? null : (from: from!, to: to!);
    ButtonStyle style(bool on, {double radius = 20, Color? color}) =>
        TextButton.styleFrom(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
          backgroundColor: on ? color ?? colors.onSurface : Colors.transparent,
          foregroundColor: on && color == null
              ? colors.surface
              : colors.onSurface,
          side: BorderSide(color: colors.outlineVariant),
        );
    const letters = TextStyle(fontSize: 14, fontWeight: FontWeight.w600);
    Widget monthButton(int number) {
      final seen = within(monthSpan(year, number), first, today);
      final on =
          seen != null &&
          chosen != null &&
          !seen.from.isBefore(chosen.from) &&
          !seen.to.isAfter(chosen.to);
      return SizedBox(
        height: 50 * letterGrowth(context),
        child: Semantics(
          selected: on,
          child: TextButton(
            key: ValueKey('period.pick.$year-$number'),
            style: style(
              on,
              radius: 16,
              color: Color.alphaBlend(
                colors.primary.withValues(alpha: .24),
                Theme.of(context).cardColor,
              ),
            ).copyWith(
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 4),
              ),
            ),
            onPressed: seen == null ? null : () => mark(monthSpan(year, number)),
            child: Text(
              monthName(number, english: english),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: letters,
            ),
          ),
        ),
      );
    }

    final columns = wide ? 4 : 3;
    return ConstrainedBox(
      // As tall as the days, so that the panel does not jump.
      constraints: BoxConstraints(minHeight: 324 * letterGrowth(context)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 14,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var y = first.year; y <= today.year; y++)
                Semantics(
                  selected: y == year,
                  child: TextButton(
                    key: ValueKey('period.year.$y'),
                    style: style(y == year),
                    onPressed: () => setState(() => year = y),
                    child: Text('$y', style: letters),
                  ),
                ),
            ],
          ),
          for (var row = 0; row < 12 ~/ columns; row++)
            Row(
              spacing: 8,
              children: [
                for (var i = 0; i < columns; i++)
                  Expanded(child: monthButton(row * columns + i + 1)),
              ],
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                key: const ValueKey('period.whole_year'),
                onPressed: () => mark(yearSpan(year)),
                child: Text(
                  uiFormat(context, 'Usar $year inteiro', 'Use all of $year'),
                ),
              ),
              TextButton(
                key: const ValueKey('period.back'),
                style: TextButton.styleFrom(side: BorderSide.none),
                onPressed: () => setState(() => months = false),
                child: Text(
                  uiFormat(context, 'Voltar aos dias', 'Back to the days'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _end(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final whole = from != null && to != null;
    final span = whole ? (from: from!, to: to!) : null;
    final many = span == null ? 0 : daysIn(span);
    return Container(
      padding: const EdgeInsets.only(top: 14),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Row(
        spacing: 10,
        children: [
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    span == null
                        ? uiFormat(
                            context,
                            'Escolha o último dia',
                            'Choose the last day',
                          )
                        : spanName(span, english: english),
                    key: const ValueKey('period.summary'),
                    style: displayStyle(
                      17,
                      color: colors.onSurface,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    span == null
                        ? uiFormat(
                            context,
                            'Ou o mesmo dia de novo',
                            'Or the same day again',
                          )
                        : '${thousands(context, many)} ${many == 1 ? uiFormat(context, 'dia', 'day') : uiFormat(context, 'dias', 'days')}',
                    style: TextStyle(
                      fontSize: 13,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          OutlinedButton(
            key: const ValueKey('period.cancel'),
            onPressed: () => Navigator.pop(context),
            child: const UiText('Cancelar'),
          ),
          FilledButton(
            key: const ValueKey('period.apply'),
            style: FilledButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: onAccentColor(colors.primary),
            ),
            onPressed: whole && !fromWrong && !toWrong ? apply : null,
            child: const UiText('Aplicar'),
          ),
        ],
      ),
    );
  }
}
