import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/entry.dart';

const _channel = MethodChannel('burplog/export');

/// Opens the iPhone's share sheet with a JSON file of [entries].
Future<void> shareAsJson(List<Entry> entries, {required String fileName}) =>
    _channel.invokeMethod('share', {
      'name': fileName,
      'text': entriesToJson(entries),
    });

String entriesToJson(List<Entry> entries) =>
    const JsonEncoder.withIndent('  ')
        .convert([for (final entry in entries) _toJson(entry)]);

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
