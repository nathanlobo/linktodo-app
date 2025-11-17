import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/link_item.dart';

/// Local database helper for offline storage
class LocalDatabase {
  static Database? _database;
  static const String _dbName = 'linkhub_local.db';
  static const String _linksTable = 'offline_links';
  static const String _notepadTable = 'notepad';

  /// Get database instance
  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  /// Initialize database
  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);

    return await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        // Create offline links table
        await db.execute('''
          CREATE TABLE $_linksTable (
            id TEXT PRIMARY KEY,
            userId TEXT NOT NULL,
            url TEXT NOT NULL,
            title TEXT NOT NULL,
            description TEXT,
            imageUrl TEXT,
            domain TEXT,
            categoryId TEXT,
            favorite INTEGER DEFAULT 0,
            createdAt INTEGER NOT NULL,
            updatedAt INTEGER NOT NULL,
            synced INTEGER DEFAULT 0
          )
        ''');

        // Create notepad table
        await db.execute('''
          CREATE TABLE $_notepadTable (
            userId TEXT PRIMARY KEY,
            content TEXT,
            updatedAt INTEGER NOT NULL
          )
        ''');
      },
    );
  }

  // ====== Offline Links ======

  /// Save link to local database (for offline use)
  Future<void> saveOfflineLink(String userId, LinkItem link, {bool synced = false}) async {
    final db = await database;
    await db.insert(
      _linksTable,
      {
        'id': link.id.isEmpty ? DateTime.now().millisecondsSinceEpoch.toString() : link.id,
        'userId': userId,
        'url': link.url,
        'title': link.title,
        'description': link.description,
        'imageUrl': link.imageUrl,
        'domain': link.domain,
        'categoryId': link.categoryId,
        'favorite': link.favorite ? 1 : 0,
        'createdAt': link.createdAt.millisecondsSinceEpoch,
        'updatedAt': link.updatedAt.millisecondsSinceEpoch,
        'synced': synced ? 1 : 0,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Get all unsynced links
  Future<List<Map<String, dynamic>>> getUnsyncedLinks(String userId) async {
    final db = await database;
    return await db.query(
      _linksTable,
      where: 'userId = ? AND synced = 0',
      whereArgs: [userId],
    );
  }

  /// Mark link as synced
  Future<void> markLinkAsSynced(String linkId) async {
    final db = await database;
    await db.update(
      _linksTable,
      {'synced': 1},
      where: 'id = ?',
      whereArgs: [linkId],
    );
  }

  /// Delete synced links
  Future<void> deleteSyncedLinks(String userId) async {
    final db = await database;
    await db.delete(
      _linksTable,
      where: 'userId = ? AND synced = 1',
      whereArgs: [userId],
    );
  }

  /// Get all offline links
  Future<List<Map<String, dynamic>>> getAllOfflineLinks(String userId) async {
    final db = await database;
    return await db.query(
      _linksTable,
      where: 'userId = ?',
      whereArgs: [userId],
      orderBy: 'createdAt DESC',
    );
  }

  /// Delete offline link
  Future<void> deleteOfflineLink(String linkId) async {
    final db = await database;
    await db.delete(
      _linksTable,
      where: 'id = ?',
      whereArgs: [linkId],
    );
  }

  /// Update offline link
  Future<void> updateOfflineLink(String linkId, Map<String, dynamic> updates) async {
    final db = await database;
    await db.update(
      _linksTable,
      updates,
      where: 'id = ?',
      whereArgs: [linkId],
    );
  }

  // ====== Notepad ======

  /// Save notepad content locally
  Future<void> saveNotepad(String userId, String content) async {
    final db = await database;
    await db.insert(
      _notepadTable,
      {
        'userId': userId,
        'content': content,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Get notepad content
  Future<String?> getNotepad(String userId) async {
    final db = await database;
    final result = await db.query(
      _notepadTable,
      where: 'userId = ?',
      whereArgs: [userId],
    );
    
    if (result.isEmpty) return null;
    return result.first['content'] as String?;
  }

  /// Clear all data (for sign out)
  Future<void> clearAllData() async {
    final db = await database;
    await db.delete(_linksTable);
    await db.delete(_notepadTable);
  }
}
