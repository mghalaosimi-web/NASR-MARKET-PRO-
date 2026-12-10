import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:abdulmalik_erp/src/server/api_server.dart';
import 'package:abdulmalik_erp/src/server/db.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('nasr_backup_restore_test_');
  });

  tearDown(() async {
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  File makeDatabase(String path, String marker) {
    final db = sqlite3.open(path);
    db.execute('CREATE TABLE shop (id TEXT PRIMARY KEY, name TEXT NOT NULL)');
    db.execute('CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
    db.execute("INSERT INTO shop(id, name) VALUES ('shop-1', 'Test shop')");
    db.execute("INSERT INTO settings(key, value) VALUES ('marker', '$marker')");
    db.userVersion = AppDb.currentSchemaVersion;
    db.close();
    return File(path);
  }

  File makeArchive(String path, File database, {bool includeLogo = false, bool includeAssets = false}) {
    final archive = Archive();
    final bytes = database.readAsBytesSync();
    archive.addFile(ArchiveFile('nasr_market.db', bytes.length, bytes));
    final manifest = utf8.encode(jsonEncode({
      'app': 'nasr_market_pro',
      'version': '1.0.0+1',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'serverId': 'test-server',
    }));
    archive.addFile(ArchiveFile('backup.json', manifest.length, manifest));
    if (includeLogo) archive.addFile(ArchiveFile('logo.png', 3, [1, 2, 3]));
    if (includeAssets) archive.addFile(ArchiveFile('files/product-photo.bin', 3, [6, 5, 4]));
    final encoded = ZipEncoder().encode(archive);
    return File(path)..writeAsBytesSync(encoded, flush: true);
  }

  String markerIn(String path) {
    final db = sqlite3.open(path);
    try {
      return db.select("SELECT value FROM settings WHERE key = 'marker'").single['value'] as String;
    } finally {
      db.close();
    }
  }

  test('accepts a complete NASR backup after SQLite integrity preflight', () {
    final source = makeDatabase('${dir.path}/source.db', 'from-backup');
    final zip = makeArchive('${dir.path}/valid.zip', source);
    expect(backupArchiveIsValid(zip.path), isTrue);
  });

  test('rejects a backup created by a newer unsupported schema version', () {
    final source = makeDatabase('${dir.path}/future.db', 'future-schema');
    final db = sqlite3.open(source.path);
    db.userVersion = AppDb.currentSchemaVersion + 1;
    db.close();
    final zip = makeArchive('${dir.path}/future.zip', source);
    expect(backupArchiveIsValid(zip.path), isFalse);
  });

  test('rejects a structurally valid backup with foreign-key violations', () {
    final source = makeDatabase('${dir.path}/orphan.db', 'orphan');
    final raw = sqlite3.open(source.path);
    try {
      raw.execute('CREATE TABLE parent_record (id TEXT PRIMARY KEY)');
      raw.execute(
        'CREATE TABLE child_record (id TEXT PRIMARY KEY, parent_id TEXT NOT NULL REFERENCES parent_record(id))',
      );
      raw.execute("INSERT INTO child_record(id, parent_id) VALUES ('orphan', 'missing-parent')");
    } finally {
      raw.close();
    }
    final zip = makeArchive('${dir.path}/orphan.zip', source);
    expect(backupArchiveIsValid(zip.path), isFalse);
  });

  test('rejects a corrupt archive without changing the active database', () {
    final active = makeDatabase('${dir.path}/nasr_market.db', 'keep-me');
    Directory('${dir.path}/backups').createSync(recursive: true);
    final zip = File('${dir.path}/backups/corrupt.zip')..writeAsBytesSync([1, 2, 3, 4, 5]);
    File('${dir.path}/restore.pending').writeAsStringSync(zip.path);

    expect(backupArchiveIsValid(zip.path), isFalse);
    expect(() => applyPendingRestore(dir.path), throwsA(anything));
    expect(markerIn(active.path), 'keep-me');
    expect(File('${dir.path}/restore.pending').existsSync(), isTrue);
  });

  test('restores database and assets, retaining a pre-restore safety snapshot', () {
    final active = makeDatabase('${dir.path}/nasr_market.db', 'old-data');
    final source = makeDatabase('${dir.path}/source.db', 'restored-data');
    Directory('${dir.path}/backups').createSync(recursive: true);
    final backup = makeArchive('${dir.path}/backups/valid.zip', source);
    File('${dir.path}/restore.pending').writeAsStringSync(backup.path);
    File('${dir.path}/logo.png').writeAsBytesSync([9, 8, 7]);
    Directory('${dir.path}/files').createSync();
    File('${dir.path}/files/photo.bin').writeAsBytesSync([6, 5, 4]);

    applyPendingRestore(dir.path);

    expect(markerIn(active.path), 'restored-data');
    expect(File('${dir.path}/restore.pending').existsSync(), isFalse);
    expect(Directory('${dir.path}/files').existsSync(), isTrue);
    expect(Directory('${dir.path}/backups').listSync().any((e) => e.path.contains('before-restore-')), isTrue);
  });

  test('restores a full current-schema shop database and verifies restored asset hashes', () {
    final activePath = '${dir.path}/nasr_market.db';
    final active = AppDb.open(activePath);
    active.execute(
      'INSERT INTO shop(id, name, created_at) VALUES(?, ?, ?)',
      ['shop-1', 'Old shop', DateTime.utc(2026, 1, 1).toIso8601String()],
    );
    active.setSetting('restore_marker', 'old-data');
    active.close();

    final sourcePath = '${dir.path}/source.db';
    final source = AppDb.open(sourcePath);
    source.execute(
      'INSERT INTO shop(id, name, created_at) VALUES(?, ?, ?)',
      ['shop-1', 'Restored shop', DateTime.utc(2026, 12, 10).toIso8601String()],
    );
    source.setSetting('restore_marker', 'restored-data');
    expect(source.integrity(full: true), 'ok');
    source.close();

    Directory('${dir.path}/backups').createSync(recursive: true);
    final backup = makeArchive(
      '${dir.path}/backups/full-shop.zip',
      File(sourcePath),
      includeLogo: true,
      includeAssets: true,
    );
    File('${dir.path}/restore.pending').writeAsStringSync(backup.path);
    File('${dir.path}/logo.png').writeAsBytesSync([9, 8, 7]);
    Directory('${dir.path}/files').createSync();
    File('${dir.path}/files/old-photo.bin').writeAsBytesSync([1, 2, 3]);

    applyPendingRestore(dir.path);

    final restored = AppDb.open(activePath);
    try {
      expect(restored.select('SELECT name FROM shop').single['name'], 'Restored shop');
      expect(restored.setting('restore_marker'), 'restored-data');
      expect(restored.integrity(full: true), 'ok');
    } finally {
      restored.close();
    }
    expect(File('${dir.path}/logo.png').readAsBytesSync(), [1, 2, 3]);
    expect(
      File('${dir.path}/files/product-photo.bin').readAsBytesSync(),
      [6, 5, 4],
    );
    expect(File('${dir.path}/files/old-photo.bin').existsSync(), isFalse);
    expect(
      Directory('${dir.path}/backups').listSync().any((e) => e.path.contains('before-restore-')),
      isTrue,
    );
  });

  test('rejects path traversal entries', () {
    final source = makeDatabase('${dir.path}/source.db', 'safe');
    final bytes = source.readAsBytesSync();
    final manifest = utf8.encode(
      '{"app":"nasr_market_pro","version":"1.0.0+1","createdAt":"2026-12-05T00:00:00Z"}',
    );
    final archive = Archive()
      ..addFile(ArchiveFile('nasr_market.db', bytes.length, bytes))
      ..addFile(ArchiveFile('../escape.txt', 1, [1]))
      ..addFile(ArchiveFile('backup.json', manifest.length, manifest));
    final zip = File('${dir.path}/traversal.zip')
      ..writeAsBytesSync(ZipEncoder().encode(archive));
    expect(backupArchiveIsValid(zip.path), isFalse);
    expect(File('${dir.parent.path}/escape.txt').existsSync(), isFalse);
  });
  test('rolls back the active database when an asset swap fails after database replacement', () {
    final active = makeDatabase('${dir.path}/nasr_market.db', 'keep-original');
    final source = makeDatabase('${dir.path}/source.db', 'should-not-remain');
    Directory('${dir.path}/backups').createSync(recursive: true);
    final backup = makeArchive('${dir.path}/backups/with-logo.zip', source, includeLogo: true);
    File('${dir.path}/restore.pending').writeAsStringSync(backup.path);
    // A directory at the logo file path forces the later asset rename to fail
    // after the staged database has already been installed.
    Directory('${dir.path}/logo.png').createSync();

    expect(() => applyPendingRestore(dir.path), throwsA(anything));
    expect(markerIn(active.path), 'keep-original');
    expect(File('${dir.path}/restore.pending').existsSync(), isTrue);
    expect(Directory('${dir.path}/backups').listSync().any((e) => e.path.contains('before-restore-')), isTrue);
  });
}
