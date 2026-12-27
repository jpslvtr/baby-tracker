import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/entry.dart';
import '../models/family_settings.dart';

const _channel = MethodChannel('burplog/export');

/// Opens the iPhone's share sheet with a JSON file.
Future<void> shareJson(String json, {required String fileName}) =>
    _channel.invokeMethod('share', {'name': fileName, 'text': json});

/// Vitamin D is kept by day rather than by time, so its days come last.
String exportJson(List<Entry> entries, Iterable<CalendarDay> vitaminDDays) =>
    const JsonEncoder.withIndent('  ').convert([
      for (final entry in entries) _toJson(entry),
      for (final day in vitaminDDays) {'type': 'Vitamin D', 'date': '$day'},
    ]);

Map<String, Object?> _toJson(Entry entry) {
  String time(DateTime instant) => instant.toUtc().toIso8601String();
  num plain(double amount) =>
      amount == amount.roundToDouble() ? amount.round() : amount;
  final stored = entry.toMap();
  final volume = switch (entry) {
    BottleEntry(:final volume) || PumpEntry(:final volume) => volume,
    _ => null,
  };
  return {
    'type': stored['type'],
    if (entry is BottleEntry) 'subType': stored['subType'],
    'startTime': time(entry.start),
    if (entry is SleepEntry)
      'endTime': entry.end == null ? null : time(entry.end!),
    if (entry is DiaperEntry) 'diaperType': stored['diaperType'],
    if (volume != null) ...{
      'amount': plain(volume.amount),
      'unit': volume.unit.name,
    },
    'notes': entry.notes,
  };
}
