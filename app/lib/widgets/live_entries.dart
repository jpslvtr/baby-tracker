import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models/entry.dart';
import 'common.dart';

/// Builds with the entries between two moments, newest first, and can include
/// some from the last few days. Those load apart from older ones, so that they
/// show first and a new entry does not load the whole history again.
class LiveEntries extends StatelessWidget {
  const LiveEntries({
    super.key,
    required this.ready,
    required this.from,
    required this.to,
    required this.builder,
  });

  final Ready ready;
  final DateTime from;
  final DateTime to;
  final Widget Function(List<Entry> entries, {required bool isComplete})
  builder;

  @override
  Widget build(BuildContext context) {
    final Ready(:family, :clock) = ready;
    final store = context.read<AppState>().store;
    final recentDays = clock.recentDays;
    final olderEnd = to.isBefore(recentDays.from) ? to : recentDays.from;
    return LiveQuery<List<Entry>>(
      query: (family.id, recentDays),
      watch: () => store.watchRecent(family, clock),
      builder: (_, recent) => from.isBefore(olderEnd)
          ? LiveQuery<List<Entry>>(
              query: (family.id, from, olderEnd),
              watch: () => store.watchBetween(family, from, olderEnd),
              builder: (_, older) => builder([
                ...?recent,
                ...?older,
              ], isComplete: recent != null && older != null),
            )
          : builder(recent ?? const [], isComplete: recent != null),
    );
  }
}
