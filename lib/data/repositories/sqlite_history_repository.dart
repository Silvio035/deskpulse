import 'dart:developer' as dev;

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../core/config/app_config.dart';
import '../../domain/entities/history.dart';
import '../../domain/repositories/history_repository.dart';
import '../mock/demo_history_seeder.dart';

/// Local history in SQLite with two resolutions:
/// - `raw`: one row per metric every few seconds, kept for 24 hours;
/// - `minute`: per-minute aggregates, kept for a month.
/// Short ranges read `raw`, long ranges read `minute`.
class SqliteHistoryRepository implements HistoryRepository {
  Database? _db;

  Future<Database> get _database async => _db ??= await _open();

  Future<Database> _open() async {
    final dir = await getDatabasesPath();
    return openDatabase(
      p.join(dir, 'deskpulse_history.db'),
      version: 1,
      onCreate: (db, _) async {
        for (final t in ['raw', 'minute']) {
          await db.execute(
            'CREATE TABLE $t (source INTEGER NOT NULL, metric TEXT NOT NULL, '
            'ts INTEGER NOT NULL, value REAL NOT NULL)',
          );
          await db.execute('CREATE INDEX ${t}_idx ON $t (source, metric, ts)');
        }
        await db.execute('CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT)');
      },
    );
  }

  @override
  Future<void> init() async {
    await _database;
  }

  @override
  Future<void> record(
    HistorySource source,
    DateTime time,
    Map<HistoryMetric, double> values,
  ) =>
      _insert('raw', source, time, values);

  @override
  Future<void> recordMinute(
    HistorySource source,
    DateTime minute,
    Map<HistoryMetric, double> values,
  ) =>
      _insert('minute', source, minute, values);

  Future<void> _insert(
    String table,
    HistorySource source,
    DateTime time,
    Map<HistoryMetric, double> values,
  ) async {
    if (values.isEmpty) return;
    try {
      final db = await _database;
      final batch = db.batch();
      final ts = time.millisecondsSinceEpoch;
      for (final e in values.entries) {
        if (!e.value.isFinite) continue;
        batch.insert(table, {
          'source': source.index,
          'metric': e.key.key,
          'ts': ts,
          'value': e.value,
        });
      }
      await batch.commit(noResult: true);
    } catch (e) {
      dev.log('History insert failed: $e', name: 'deskpulse.history');
    }
  }

  @override
  Future<List<MetricPoint>> query(
    HistorySource source,
    HistoryMetric metric,
    HistoryRange range, {
    Duration? bucket,
  }) async {
    try {
      final db = await _database;
      final now = DateTime.now().millisecondsSinceEpoch;
      final from = now - range.span.inMilliseconds;
      final width = (bucket ?? range.bucket).inMilliseconds;
      // Align buckets to local time so hourly/daily bars start on the hour/day.
      final offset = DateTime.now().timeZoneOffset.inMilliseconds;
      final agg = metric.aggregation == Aggregation.sum ? 'SUM' : 'AVG';
      final table = range.span <= const Duration(hours: 6) ? 'raw' : 'minute';
      final rows = await db.rawQuery(
        'SELECT ((ts + ?) / ?) * ? - ? AS b, $agg(value) AS v FROM $table '
        'WHERE source = ? AND metric = ? AND ts >= ? GROUP BY b ORDER BY b',
        [offset, width, width, offset, source.index, metric.key, from],
      );
      return [
        for (final r in rows)
          MetricPoint(
            DateTime.fromMillisecondsSinceEpoch((r['b'] as num).toInt()),
            (r['v'] as num?)?.toDouble() ?? 0,
          ),
      ];
    } catch (e) {
      dev.log('History query failed: $e', name: 'deskpulse.history');
      return const [];
    }
  }

  @override
  Future<void> seedDemoIfEmpty() async {
    final db = await _database;
    final done = await db.query('meta', where: 'key = ?', whereArgs: ['demo_seeded']);
    if (done.isNotEmpty) return;

    final now = DateTime.now();
    Future<void> fill(String table, DateTime from, Duration step) async {
      var batch = db.batch();
      var n = 0;
      for (final row in DemoHistorySeeder.generate(from: from, to: now, step: step)) {
        final ts = row.time.millisecondsSinceEpoch;
        for (final e in row.values.entries) {
          batch.insert(table, {
            'source': HistorySource.demo.index,
            'metric': e.key.key,
            'ts': ts,
            'value': e.value,
          });
        }
        if (++n % 500 == 0) {
          await batch.commit(noResult: true);
          batch = db.batch();
        }
      }
      await batch.commit(noResult: true);
    }

    await fill('minute', now.subtract(const Duration(days: 30)), const Duration(minutes: 5));
    await fill('raw', now.subtract(const Duration(hours: 6)), const Duration(seconds: 30));
    await db.insert('meta', {'key': 'demo_seeded', 'value': now.toIso8601String()});
  }

  @override
  Future<void> prune() async {
    try {
      final db = await _database;
      final now = DateTime.now();
      await db.delete('raw',
          where: 'ts < ?',
          whereArgs: [now.subtract(AppConfig.rawRetention).millisecondsSinceEpoch]);
      await db.delete('minute',
          where: 'ts < ?',
          whereArgs: [now.subtract(AppConfig.minuteRetention).millisecondsSinceEpoch]);
    } catch (e) {
      dev.log('History prune failed: $e', name: 'deskpulse.history');
    }
  }

  @override
  Future<void> clear(HistorySource source) async {
    final db = await _database;
    await db.delete('raw', where: 'source = ?', whereArgs: [source.index]);
    await db.delete('minute', where: 'source = ?', whereArgs: [source.index]);
    if (source == HistorySource.demo) {
      await db.delete('meta', where: 'key = ?', whereArgs: ['demo_seeded']);
    }
  }
}
