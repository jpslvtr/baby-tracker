import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models/entry.dart';
import '../models/family_settings.dart';
import '../services/family_clock.dart';
import '../services/stats.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/controls.dart';
import '../widgets/stat_group.dart';

const _edge = 16.0;
const _gap = 10.0;

/// Every day since the first week, side by side. Scrolling moves through the
/// days, and the week named at the top follows.
class WeekView extends StatefulWidget {
  const WeekView({super.key, required this.ready, required this.weekStart});

  final Ready ready;
  final Weekday weekStart;

  @override
  State<WeekView> createState() => _WeekViewState();
}

class _WeekViewState extends State<WeekView> {
  late final CalendarDay _today = widget.ready.clock.today;
  late final CalendarDay _thisWeek = _today.weekStart(widget.weekStart);
  late final CalendarDay _firstWeek = widget.ready.settings.birthDate.weekStart(
    widget.weekStart,
  );
  late final int _weekCount = max(0, _firstWeek.daysUntil(_thisWeek) ~/ 7) + 1;
  late final ScrollController _scroll = ScrollController(
    initialScrollOffset: _offsetCentering(_today),
  )..addListener(_followScroll);
  late CalendarDay _week = _thisWeek;
  bool _isAtToday = true;
  double? _shownDayWidth;

  /// Fits a full line of totals, and grows with the phone's text size.
  double get _cardWidth => MediaQuery.textScalerOf(context).scale(250);
  double get _dayWidth => _cardWidth + _gap;
  double get _screenWidth => MediaQuery.sizeOf(context).width;

  double _offsetOf(CalendarDay day) => _firstWeek.daysUntil(day) * _dayWidth;

  double _offsetCentering(CalendarDay day) =>
      max(0, _offsetOf(day) + _edge + (_cardWidth - _screenWidth) / 2);

  /// Bigger or smaller text changes the width of the days, so the one in the
  /// middle has to be found again.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final width = _dayWidth;
    final oldWidth = _shownDayWidth;
    _shownDayWidth = width;
    if (oldWidth == null || oldWidth == width || !_scroll.hasClients) return;
    final toCenter = _screenWidth / 2 - _edge;
    final daysToCenter = (_scroll.offset + toCenter) / oldWidth;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _jump(max(0, daysToCenter * width - toCenter));
    });
  }

  void _followScroll() {
    final atToday = min(
      _offsetCentering(_today),
      _scroll.position.maxScrollExtent,
    );
    final isAtToday = (_scroll.offset - atToday).abs() < 1;
    if (isAtToday != _isAtToday) setState(() => _isAtToday = isAtToday);
    final center = _scroll.offset + _screenWidth / 2 - _edge;
    final index = (center / (_dayWidth * 7)).floor().clamp(0, _weekCount - 1);
    final week = _firstWeek.addDays(index * 7);
    if (week != _week) setState(() => _week = week);
  }

  void _jump(double offset) =>
      _scroll.jumpTo(min(offset, _scroll.position.maxScrollExtent));

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: _edge),
        child: _header(),
      ),
      Expanded(
        child: ListView.builder(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(left: _edge, right: _edge - _gap),
          itemExtent: _dayWidth * 7,
          // The weeks on either side load before they are reached.
          scrollCacheExtent: ScrollCacheExtent.pixels(_dayWidth * 7),
          itemCount: _weekCount,
          itemBuilder: (_, index) => _WeekCards(
            ready: widget.ready,
            week: _firstWeek.addDays(index * 7),
            cardWidth: _cardWidth,
          ),
        ),
      ),
    ],
  );

  Widget _header() {
    final canGoBack = _firstWeek < _week;
    final canGoForward = _week < _thisWeek;
    Widget arrow(String label, String message, VoidCallback? onPressed) =>
        SizedBox(
          width: 45,
          child: Tooltip(
            message: message,
            child: AppButton(
              label,
              padding: const EdgeInsets.symmetric(vertical: 9),
              onPressed: onPressed,
            ),
          ),
        );

    return Section(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              arrow(
                '<',
                'Previous week',
                canGoBack ? () => _jump(_offsetOf(_week.addDays(-7))) : null,
              ),
              Expanded(
                child: Text(
                  '${FamilyClock.numericDay(_week)} - '
                  '${FamilyClock.numericDay(_week.addDays(6))}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              arrow(
                '>',
                'Next week',
                canGoForward ? () => _jump(_offsetOf(_week.addDays(7))) : null,
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppButton(
            'Current Week',
            fontSize: 14,
            padding: const EdgeInsets.all(10),
            onPressed: _isAtToday
                ? null
                : () => _jump(_offsetCentering(_today)),
          ),
        ],
      ),
    );
  }
}

class _WeekCards extends StatelessWidget {
  const _WeekCards({
    required this.ready,
    required this.week,
    required this.cardWidth,
  });

  final Ready ready;
  final CalendarDay week;
  final double cardWidth;

  @override
  Widget build(BuildContext context) {
    final Ready(:family, :settings, :clock) = ready;
    final store = context.read<AppState>().store;
    // One day either side, for the nights that touch the week.
    final from = clock.instantAt(week.addDays(-1));
    final to = clock.instantAt(week.addDays(8));

    return LiveQuery<List<Entry>>(
      query: (family.id, from, to),
      watch: () => store.watchBetween(family, from, to),
      builder: (context, entries) {
        if (!settings.vitaminD.isVisible) return _days(entries, const {});
        return LiveQuery<Set<CalendarDay>>(
          query: (family.id, week),
          watch: () => store.watchVitaminD(family, week, week.addDays(6)),
          builder: (_, given) => _days(given == null ? null : entries, given),
        );
      },
    );
  }

  /// [entries] is null while they load.
  Widget _days(List<Entry>? entries, Set<CalendarDay>? vitaminD) {
    final byDay = totalsByDay(entries ?? const [], ready.clock);
    return LayoutBuilder(
      builder: (_, space) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < 7; i++)
            Container(
              width: cardWidth,
              margin: const EdgeInsets.only(right: _gap),
              // Only reached on small screens, where a full day does not fit.
              child: SingleChildScrollView(
                primary: false,
                padding: const EdgeInsets.only(bottom: _edge),
                child: _DayCard(
                  minHeight: max(0, space.maxHeight - _edge),
                  ready: ready,
                  day: week.addDays(i),
                  stats: entries == null
                      ? null
                      : (
                          totals: byDay[week.addDays(i)] ?? Totals(),
                          sleep: sleepForDays(
                            entries,
                            week.addDays(i),
                            week.addDays(i),
                            ready.clock,
                            ready.settings,
                          ).duration,
                          gotVitaminD:
                              vitaminD?.contains(week.addDays(i)) ?? false,
                        ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

typedef _DayStats = ({Totals totals, Duration sleep, bool gotVitaminD});

class _DayCard extends StatelessWidget {
  const _DayCard({
    required this.minHeight,
    required this.ready,
    required this.day,
    required this.stats,
  });

  /// Fills the page on days with little to show.
  final double minHeight;

  final Ready ready;
  final CalendarDay day;

  /// Null while they load.
  final _DayStats? stats;

  @override
  Widget build(BuildContext context) {
    final isToday = day == ready.clock.today;
    return Container(
      constraints: BoxConstraints(minHeight: minHeight),
      padding: const EdgeInsets.all(14),
      decoration: context.colors.cardBox.copyWith(
        border: Border.all(
          color: isToday ? context.colors.foreground : context.colors.card,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: context.colors.border)),
            ),
            child: Text(
              '${FamilyClock.weekday(day)}\n${day.month}/${day.day}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                fontWeight: FontWeight.w600,
                color: isToday
                    ? context.colors.foreground
                    : context.colors.mutedText,
              ),
            ),
          ),
          if (stats case final stats?)
            ..._groups(context, stats)
          else
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text('Loading...'),
            ),
        ],
      ),
    );
  }

  List<Widget> _groups(BuildContext context, _DayStats stats) {
    final settings = ready.settings;
    final (:totals, :sleep, :gotVitaminD) = stats;
    final feeds = feedLines(totals, settings);
    return [
      if ((gotVitaminD || day <= ready.clock.today) &&
          settings.vitaminD.showsStat(gotVitaminD ? 1 : 0)) ...[
        const StatGroup('Vitamin D', []),
        Text(
          gotVitaminD ? 'Yes' : 'No',
          style: TextStyle(
            fontSize: 12,
            height: 1.55,
            color: gotVitaminD ? context.colors.success : context.colors.error,
          ),
        ),
      ],
      if (feeds.isNotEmpty) StatGroup('Feeds', feeds),
      if (settings.diapers.showsStat(totals.diapers))
        StatGroup('Diapers', diaperLines(totals)),
      if (settings.pumping.showsStat(totals.pumps))
        StatGroup('Pumps', pumpLines(totals)),
      if (settings.sleep.showsStat(sleep.inSeconds))
        StatGroup(
          'Sleep',
          [('Total', hoursAndMinutes(sleep))],
          smallPrint:
              '${FamilyClock.weekday(day.addDays(-1))} '
              '${hourLabel(settings.nightStartHour)} - '
              '${FamilyClock.weekday(day)} '
              '${hourLabel(settings.nightStartHour)}',
        ),
    ];
  }
}
