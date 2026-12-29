import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// On-device SQLite database. Bump [schemaVersion] and add a step to
/// [_migrations] for every schema change so updates never lose data.
///
/// The home screen widgets read and tick this database directly, so also check
/// android/app/src/main/kotlin/com/asmit/habit_builder/widget/WidgetStore.kt
/// when a table or column changes.
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static const int schemaVersion = 4;
  static const String fileName = 'habit_builder.db';

  /// Tables in dependency order (used by export/import).
  static const List<String> tables = [
    'category',
    'habit',
    'habit_log',
    'task',
    'app_lock',
    'chore_list',
    'chore',
    'chore_week_summary',
    'focus_session',
    'meta',
  ];

  static Future<AppDatabase> open() async {
    final dir = await getDatabasesPath();
    final db = await openDatabase(
      p.join(dir, fileName),
      version: schemaVersion,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        final batch = db.batch();
        for (final stmt in _createV1) {
          batch.execute(stmt);
        }
        await batch.commit(noResult: true);
        // sqflite doesn't call onUpgrade for a new database.
        await _migrate(db, 1, version);
      },
      onUpgrade: _migrate,
    );
    return AppDatabase._(db);
  }

  static Future<void> _migrate(Database db, int oldVersion, int newVersion) async {
    for (var v = oldVersion + 1; v <= newVersion; v++) {
      for (final stmt in _migrations[v] ?? const <String>[]) {
        await db.execute(stmt);
      }
    }
  }

  static const List<String> _createV1 = [
    '''CREATE TABLE habit (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      icon TEXT NOT NULL,
      colour INTEGER NOT NULL,
      scheduleType TEXT NOT NULL,
      weekdays INTEGER NOT NULL DEFAULT 127,
      timesPerWeek INTEGER NOT NULL DEFAULT 3,
      reminderTime INTEGER,
      archived INTEGER NOT NULL DEFAULT 0,
      createdAt TEXT NOT NULL,
      sortOrder INTEGER NOT NULL DEFAULT 0
    )''',
    '''CREATE TABLE habit_log (
      habitId INTEGER NOT NULL REFERENCES habit(id) ON DELETE CASCADE,
      date TEXT NOT NULL,
      done INTEGER NOT NULL DEFAULT 1,
      PRIMARY KEY (habitId, date)
    )''',
    '''CREATE TABLE task (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      title TEXT NOT NULL,
      dueDate TEXT,
      dueTime INTEGER,
      priority INTEGER NOT NULL DEFAULT 1,
      reminderTime INTEGER,
      completedAt TEXT,
      createdAt TEXT NOT NULL
    )''',
    '''CREATE TABLE chore_list (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      weekdays INTEGER NOT NULL,
      reminderTime INTEGER,
      sortOrder INTEGER NOT NULL DEFAULT 0
    )''',
    '''CREATE TABLE chore (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      listId INTEGER NOT NULL REFERENCES chore_list(id) ON DELETE CASCADE,
      title TEXT NOT NULL,
      sortOrder INTEGER NOT NULL DEFAULT 0,
      doneThisWeek INTEGER NOT NULL DEFAULT 0
    )''',
    '''CREATE TABLE chore_week_summary (
      listId INTEGER NOT NULL REFERENCES chore_list(id) ON DELETE CASCADE,
      weekStartDate TEXT NOT NULL,
      done INTEGER NOT NULL,
      total INTEGER NOT NULL,
      PRIMARY KEY (listId, weekStartDate)
    )''',
    '''CREATE TABLE focus_session (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      mode TEXT NOT NULL,
      startedAt TEXT NOT NULL,
      durationMin INTEGER NOT NULL,
      linkedType TEXT NOT NULL DEFAULT 'none',
      linkedId INTEGER
    )''',
    '''CREATE TABLE meta (
      key TEXT PRIMARY KEY,
      value TEXT
    )''',
    'CREATE INDEX idx_habit_log_date ON habit_log(date)',
    'CREATE INDEX idx_focus_started ON focus_session(startedAt)',
  ];

  /// version -> statements that upgrade from (version - 1).
  ///
  /// `habit_log.done = 1` always means "this day counts for the streak". Days
  /// off, slips and amounts below the goal are rows with `done = 0`.
  static const Map<int, List<String>> _migrations = {
    2: [
      // build | quit | measure
      "ALTER TABLE habit ADD COLUMN type TEXT NOT NULL DEFAULT 'build'",
      'ALTER TABLE habit ADD COLUMN unit TEXT',
      'ALTER TABLE habit ADD COLUMN target REAL',
      // day | week
      "ALTER TABLE habit ADD COLUMN targetPeriod TEXT NOT NULL DEFAULT 'day'",
      'ALTER TABLE habit ADD COLUMN step REAL',
      'ALTER TABLE habit ADD COLUMN categoryId INTEGER',
      // The amount, or how many times.
      'ALTER TABLE habit_log ADD COLUMN value REAL',
      // null | rest | slip
      'ALTER TABLE habit_log ADD COLUMN state TEXT',
      '''CREATE TABLE category (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        icon TEXT NOT NULL,
        sortOrder INTEGER NOT NULL DEFAULT 0
      )''',
    ],
    3: [
      // targetType: habit | task. packages: one Android package per line.
      '''CREATE TABLE app_lock (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        targetType TEXT NOT NULL,
        targetId INTEGER NOT NULL,
        packages TEXT NOT NULL,
        startTime INTEGER NOT NULL DEFAULT 0,
        enabled INTEGER NOT NULL DEFAULT 1
      )''',
    ],
    4: [
      // 1: the reminder rings like an alarm clock.
      'ALTER TABLE habit ADD COLUMN alarm INTEGER NOT NULL DEFAULT 0',
      'ALTER TABLE task ADD COLUMN alarm INTEGER NOT NULL DEFAULT 0',
    ],
  };
}
