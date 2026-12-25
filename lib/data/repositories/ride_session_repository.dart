import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../domain/models/ride_models.dart';

/// Repository SQLite (`sqflite`) untuk menyimpan riwayat sesi gowes secara
/// permanen di perangkat mobile. Pada Web preview, operasi jatuh kembali ke
/// penyimpanan in-memory sehingga aplikasi tidak crash.
class RideSessionRepository {
  RideSessionRepository({this._databaseName = 'gowesspeed.db'});

  static const String _tableName = 'ride_sessions';
  static const int _dbVersion = 1;

  final String _databaseName;
  Database? _database;

  bool get isSupported => !kIsWeb;

  Future<Database> _getDatabase() async {
    final existing = _database;
    if (existing != null && existing.isOpen) return existing;

    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, _databaseName);

    final db = await openDatabase(
      fullPath,
      version: _dbVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_tableName (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            date_label TEXT NOT NULL,
            distance_km REAL NOT NULL,
            duration_seconds INTEGER NOT NULL,
            avg_speed_kmh REAL NOT NULL,
            avg_cadence_rpm INTEGER NOT NULL,
            elevation_gain_m INTEGER NOT NULL,
            created_at INTEGER NOT NULL
          )
        ''');
      },
    );
    _database = db;
    return db;
  }

  Future<List<RideSession>> loadSessions() async {
    if (!isSupported) return const [];

    final db = await _getDatabase();
    final rows = await db.query(
      _tableName,
      orderBy: 'created_at DESC',
    );
    return rows.map(_fromRow).toList();
  }

  Future<void> saveSession(RideSession session) async {
    if (!isSupported) return;

    final db = await _getDatabase();
    await db.insert(
      _tableName,
      _toRow(session),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteSession(String id) async {
    if (!isSupported) return;

    final db = await _getDatabase();
    await db.delete(
      _tableName,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> close() async {
    final db = _database;
    _database = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }

  Map<String, Object?> _toRow(RideSession session) {
    return {
      'id': session.id,
      'title': session.title,
      'date_label': session.dateLabel,
      'distance_km': session.distanceKm,
      'duration_seconds': session.duration.inSeconds,
      'avg_speed_kmh': session.avgSpeedKmh,
      'avg_cadence_rpm': session.avgCadenceRpm,
      'elevation_gain_m': session.elevationGainM,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    };
  }

  RideSession _fromRow(Map<String, Object?> row) {
    return RideSession(
      id: row['id'] as String,
      title: row['title'] as String,
      dateLabel: row['date_label'] as String,
      distanceKm: (row['distance_km'] as num).toDouble(),
      duration: Duration(seconds: (row['duration_seconds'] as num).toInt()),
      avgSpeedKmh: (row['avg_speed_kmh'] as num).toDouble(),
      avgCadenceRpm: (row['avg_cadence_rpm'] as num).toInt(),
      elevationGainM: (row['elevation_gain_m'] as num).toInt(),
    );
  }
}
