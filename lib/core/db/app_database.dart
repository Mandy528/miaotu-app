import 'package:sqflite/sqflite.dart';

import 'database_schema.dart';

/// 本地 SQLite 访问入口：结构初始化只在这里发生，生产与测试走同一条打开路径。
class AppDatabase {
  AppDatabase({required this.factory, required this.resolvePath});

  final DatabaseFactory factory;
  final Future<String> Function() resolvePath;

  Database? _database;
  Future<Database>? _opening;

  Future<Database> open() {
    final Database? opened = _database;
    if (opened != null) {
      return Future<Database>.value(opened);
    }
    return _opening ??= _open();
  }

  Future<Database> _open() async {
    final String path = await resolvePath();
    final Database database = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: DatabaseSchema.version,
        onConfigure: DatabaseSchema.enableForeignKeys,
        onCreate: (Database db, int version) => DatabaseSchema.create(db),
      ),
    );
    _database = database;
    _opening = null;
    return database;
  }

  Future<void> close() async {
    final Database? opened = _database;
    _database = null;
    _opening = null;
    await opened?.close();
  }
}
