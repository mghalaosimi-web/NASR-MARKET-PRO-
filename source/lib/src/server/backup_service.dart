part of 'api_server.dart';

const _keepBackups = 14;

/// نسخ احتياطي أوتوماتيك كل يوم: قاعدة البيانات + الصور + اللوجو في ملف zip واحد.
/// بيتحفظ في فولدر البرنامج، ونسخة كمان في فولدر آخر إذا المحل اختاره
/// (فلاشة، أو قرص صلب آخر، أو فولدر Google Drive على الكمبيوتر لإتاحته عبر الإنترنت دون تكلفة إضافية).
extension _BackupRoutes on AbdulmalikErpServer {
  void _registerBackupRoutes(Router r) {
    r.get('/api/backups', _authed(_listBackups, only: {'owner'}));
    r.post('/api/backups', _authed((req, u) async {
      final name = await _createBackup(manual: true);
      _audit(u.id, 'backup.create', 'backup', null, name);
      return _listBackups(req, u);
    }, only: {'owner'}));
    r.patch('/api/backups/settings', _authed(_backupSettings, only: {'owner'}));
    r.post('/api/backups/restore', _authed(_stageRestore, only: {'owner'}));
  }

  Directory get _backupDir => Directory(p.join(dataDir, 'backups'))..createSync(recursive: true);

  Object? _listBackups(Request req, AuthUser u) {
    final files = _backupDir.listSync().whereType<File>().where((f) => f.path.endsWith('.zip')).toList()
      ..sort((a, b) => b.path.compareTo(a.path));
    return {
      'backups': files
          .map((f) => {'name': p.basename(f.path), 'size': f.lengthSync(), 'createdAt': f.lastModifiedSync().toUtc().toIso8601String()})
          .toList(),
      'backupDir': db.setting('backup_dir'),
      'lastBackupAt': db.setting('last_backup_at'),
      'lastBackupError': db.setting('last_backup_error'),
      'localPath': _backupDir.path,
      'restorePending': File(p.join(dataDir, 'restore.pending')).existsSync(),
    };
  }

  Future<Object?> _backupSettings(Request req, AuthUser u) async {
    final body = await _body(req);
    final dir = _optionalText(body, 'backupDir');
    if (dir != null && !Directory(dir).existsSync()) throw ApiError(400, 'المجلد غير موجود على حاسوب الخادم');
    db.setSetting('backup_dir', dir ?? '');
    if (dir != null) await _createBackup(manual: true);
    return _listBackups(req, u);
  }

  /// بيعمل نسخة لو آخر نسخة عدّى عليها أكتر من 20 ساعة.
  Future<void> _runBackupIfDue() async {
    try {
      final last = DateTime.tryParse(db.setting('last_backup_at') ?? '');
      if (last != null && DateTime.now().toUtc().difference(last).inHours < 20) return;
      if (db.selectOne('SELECT id FROM shop LIMIT 1') == null) return;
      await _createBackup();
    } catch (e) {
      db.setSetting('last_backup_error', '$e');
    }
  }

  Future<String> _createBackup({bool manual = false}) async {
    final stamp = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final name = 'nasr-market-pro-${stamp.year}-${two(stamp.month)}-${two(stamp.day)}-${two(stamp.hour)}${two(stamp.minute)}.zip';

    // نسخة متسقة من قاعدة البيانات حتى لو فيه شغل شغال
    final snapshot = File(p.join(_backupDir.path, '.snapshot.db'));
    if (snapshot.existsSync()) snapshot.deleteSync();
    db.raw.execute('VACUUM INTO ?', [snapshot.path]);

    final info = jsonEncode({'app': 'nasr_market_pro', 'version': appVersion, 'createdAt': stamp.toUtc().toIso8601String(), 'serverId': db.setting('server_id')});
    final outPath = p.join(_backupDir.path, name);
    final snapshotPath = snapshot.path, data = dataDir;
    // الضغط بيحصل في Isolate لوحده: السيرفر يفضل يرد على الأجهزة، ومن غير ما الصور كلها تتحمّل في الذاكرة
    await backupInBackground(outPath, snapshotPath, 'nasr_market.db', data, info);
    final out = File(outPath);
    snapshot.deleteSync();

    // نسخة في المجلد الآخر (لو المحل اختاره)
    final external = db.setting('backup_dir');
    String? externalError;
    if (external != null && external.isNotEmpty) {
      try {
        final dir = Directory(p.join(external, 'NASR MARKET PRO Backups'))..createSync(recursive: true);
        out.copySync(p.join(dir.path, name));
        final old = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.zip')).toList()..sort((a, b) => b.path.compareTo(a.path));
        for (final f in old.skip(_keepBackups * 2)) {
          f.deleteSync();
        }
      } catch (e) {
        externalError = 'تعذّر الحفظ في المجلد الآخر: $e';
      }
    }

    final local = _backupDir.listSync().whereType<File>().where((f) => f.path.endsWith('.zip')).toList()..sort((a, b) => b.path.compareTo(a.path));
    for (final f in local.skip(_keepBackups)) {
      f.deleteSync();
    }
    db.setSetting('last_backup_at', nowIso());
    db.setSetting('last_backup_error', externalError ?? '');
    return name;
  }

  /// الاسترجاع بيحصل وقت ما البرنامج يتفتح مرة أخرى (لأن قاعدة البيانات لا تكون مفتوحة).
  Future<Object?> _stageRestore(Request req, AuthUser u) async {
    final body = await _body(req);
    final name = p.basename(body['name'] as String? ?? '');
    final file = File(p.join(_backupDir.path, name));
    if (!name.endsWith('.zip') || !file.existsSync()) throw ApiError(404, 'النسخة غير موجودة');
    final valid = await Isolate.run(() => backupArchiveIsValid(file.path));
    if (!valid) throw ApiError(400, 'النسخة تالفة أو لا تطابق تنسيق نسخ NASR MARKET PRO');
    File(p.join(dataDir, 'restore.pending')).writeAsStringSync(file.path);
    _audit(u.id, 'backup.restore', 'backup', null, name);
    return {'ok': true, 'message': 'أغلق البرنامج على حاسوب الخادم ثم أعد تشغيله لإتمام عملية الاستعادة.'};
  }
}

/// بيتنفذ قبل فتح قاعدة البيانات: لو فيه استرجاع مستني، بيحط النسخة مكان البيانات الحالية
/// (وبيحتفظ بنسخة من البيانات الحالية للاحتياط).
/// يتحقق من الأرشيف والبيان وقاعدة SQLite دون لمس بيانات التطبيق الحالية.
bool backupArchiveIsValid(String zipPath) {
  Directory? stage;
  try {
    stage = _extractValidatedBackup(zipPath, Directory.systemTemp.path);
    return true;
  } catch (_) {
    return false;
  } finally {
    if (stage != null && stage.existsSync()) stage.deleteSync(recursive: true);
  }
}

/// يفك الأرشيف إلى مجلد مرحلي بعد تطبيق قائمة سماح صارمة وفحص قاعدة البيانات.
Directory _extractValidatedBackup(String zipPath, String parentDir) {
  final zip = File(zipPath);
  if (!zip.existsSync() || zip.lengthSync() == 0 || zip.lengthSync() > 512 * 1024 * 1024) {
    throw const FormatException('Invalid backup archive size');
  }

  final archive = ZipDecoder().decodeBytes(zip.readAsBytesSync(), verify: true);
  if (archive.files.isEmpty || archive.files.length > 10000) {
    throw const FormatException('Invalid backup entry count');
  }

  final stage = Directory(p.join(parentDir, '.restore-stage-${DateTime.now().microsecondsSinceEpoch}'))
    ..createSync(recursive: true);
  var dbCount = 0;
  var manifestCount = 0;
  var totalBytes = 0;
  try {
    for (final entry in archive.files) {
      if (!entry.isFile) continue;
      final name = entry.name.replaceAll(r'\', '/');
      final parts = name.split('/');
      final allowed = name == 'nasr_market.db' ||
          name == 'backup.json' ||
          name == 'logo.png' ||
          (parts.length == 2 && parts.first == 'files' &&
              RegExp(r'^[A-Za-z0-9._-]{1,180}$').hasMatch(parts.last) &&
              parts.last != '.' && parts.last != '..');
      if (!allowed || name.startsWith('/') || name.contains(':') ||
          parts.any((part) => part.isEmpty || part == '.' || part == '..')) {
        throw const FormatException('Unsafe or unsupported backup entry path');
      }

      final bytes = entry.content;
      if (bytes.length != entry.size || bytes.length > 64 * 1024 * 1024) {
        throw const FormatException('Invalid backup entry payload');
      }
      totalBytes += bytes.length;
      if (totalBytes > 1024 * 1024 * 1024) {
        throw const FormatException('Backup expands beyond the supported limit');
      }
      if (name == 'nasr_market.db') dbCount++;
      if (name == 'backup.json') manifestCount++;
      if (dbCount > 1 || manifestCount > 1) {
        throw const FormatException('Duplicate database or manifest entry');
      }

      final target = File(p.joinAll([stage.path, ...parts]));
      target.parent.createSync(recursive: true);
      target.writeAsBytesSync(bytes, flush: true);
    }

    if (dbCount != 1 || manifestCount != 1) {
      throw const FormatException('Backup database or manifest is missing');
    }

    final manifestFile = File(p.join(stage.path, 'backup.json'));
    final manifest = jsonDecode(utf8.decode(manifestFile.readAsBytesSync()));
    if (manifest is! Map<String, dynamic> ||
        manifest['app'] != 'nasr_market_pro' ||
        manifest['version'] is! String) {
      throw const FormatException('Backup manifest is invalid');
    }
    final createdAt = manifest['createdAt'];
    if (createdAt is! String || DateTime.tryParse(createdAt) == null) {
      throw const FormatException('Backup manifest timestamp is invalid');
    }

    final databasePath = p.join(stage.path, 'nasr_market.db');
    final database = sqlite3.sqlite3.open(databasePath);
    try {
      final checks = database.select('PRAGMA integrity_check');
      if (checks.length != 1 || checks.first.values.first != 'ok') {
        throw const FormatException('SQLite integrity_check failed');
      }
      final foreignKeys = database.select('PRAGMA foreign_key_check');
      if (foreignKeys.isNotEmpty) {
        throw const FormatException('SQLite foreign_key_check failed');
      }
      final version = database.userVersion;
      if (version < 1 || version > AppDb.currentSchemaVersion) {
        throw FormatException('Unsupported database schema version: $version');
      }
      final tables = database.select(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name IN ('shop', 'settings')",
      ).map((row) => row['name']).toSet();
      if (!tables.containsAll({'shop', 'settings'})) {
        throw const FormatException('Backup is not a NASR MARKET PRO database');
      }
    } finally {
      database.dispose();
    }

    Directory(p.join(stage.path, 'files')).createSync(recursive: true);
    return stage;
  } catch (_) {
    if (stage.existsSync()) stage.deleteSync(recursive: true);
    rethrow;
  }
}

/// يُنفذ قبل فتح SQLite. لا تُحذف علامة pending إلا بعد اكتمال الاستبدال.
void applyPendingRestore(String dataDir) {
  final pending = File(p.join(dataDir, 'restore.pending'));
  if (!pending.existsSync()) return;

  final zipPath = pending.readAsStringSync().trim();
  final zip = File(zipPath);
  if (!zip.existsSync()) {
    throw StateError('ملف النسخة الاحتياطية المطلوب استعادته غير موجود؛ تم الاحتفاظ بعلامة الاستعادة.');
  }
  final backupRoot = p.normalize(p.absolute(p.join(dataDir, 'backups')));
  final selectedZip = p.normalize(zip.absolute.path);
  if (!p.isWithin(backupRoot, selectedZip)) {
    throw StateError('مسار النسخة الاحتياطية خارج مجلد النسخ المعتمد؛ تم الاحتفاظ بعلامة الاستعادة.');
  }

  Directory? stage;
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final safety = Directory(p.join(dataDir, 'backups', 'before-restore-$stamp'))
    ..createSync(recursive: true);
  final dbFile = File(p.join(dataDir, 'nasr_market.db'));
  final walFile = File('${dbFile.path}-wal');
  final shmFile = File('${dbFile.path}-shm');
  final logoFile = File(p.join(dataDir, 'logo.png'));
  final filesDir = Directory(p.join(dataDir, 'files'));
  final moved = <String, String>{};
  final installed = <String>[];

  void moveExisting(FileSystemEntity entity, String backupName) {
    if (!entity.existsSync()) return;
    final target = p.join(safety.path, backupName);
    entity.renameSync(target);
    moved[entity.path] = target;
  }

  void install(String source, String target) {
    final entity = FileSystemEntity.typeSync(source);
    if (entity == FileSystemEntityType.notFound) return;
    if (entity == FileSystemEntityType.directory) {
      Directory(source).renameSync(target);
    } else {
      File(source).renameSync(target);
    }
    installed.add(target);
  }

  try {
    stage = _extractValidatedBackup(zip.path, dataDir);
    moveExisting(dbFile, 'nasr_market.db');
    moveExisting(walFile, 'nasr_market.db-wal');
    moveExisting(shmFile, 'nasr_market.db-shm');
    moveExisting(logoFile, 'logo.png');
    moveExisting(filesDir, 'files');

    install(p.join(stage.path, 'nasr_market.db'), dbFile.path);
    install(p.join(stage.path, 'logo.png'), logoFile.path);
    install(p.join(stage.path, 'files'), filesDir.path);

    pending.deleteSync();
  } catch (error) {
    for (final path in installed.reversed) {
      final type = FileSystemEntity.typeSync(path);
      if (type == FileSystemEntityType.directory) {
        Directory(path).deleteSync(recursive: true);
      } else if (type == FileSystemEntityType.file) {
        File(path).deleteSync();
      }
    }
    Object? rollbackError;
    for (final entry in moved.entries.toList().reversed) {
      try {
        final source = entry.value;
        final target = entry.key;
        if (FileSystemEntity.typeSync(source) == FileSystemEntityType.directory) {
          Directory(source).renameSync(target);
        } else if (FileSystemEntity.typeSync(source) == FileSystemEntityType.file) {
          File(source).renameSync(target);
        }
      } catch (e) {
        rollbackError ??= e;
      }
    }
    if (rollbackError != null) {
      throw StateError('فشلت الاستعادة ($error) وفشل التراجع الآمن ($rollbackError). احتفظ بمجلد ${safety.path} يدوياً.');
    }
    rethrow;
  } finally {
    if (stage != null && stage.existsSync()) stage.deleteSync(recursive: true);
  }
}

Future<void> backupInBackground(String outPath, String snapshotPath, String dbName, String dataDir, String infoJson) =>
    Isolate.run(() => writeBackupZip(outPath, snapshotPath, dbName, dataDir, infoJson));

/// بيكتب ملف النسخة الاحتياطية على الديسك مباشرة (بيتنادى في Isolate لوحده).
Future<void> writeBackupZip(String outPath, String snapshotPath, String dbName, String dataDir, String infoJson) async {
  final enc = ZipFileEncoder()..create(outPath);
  await enc.addFile(File(snapshotPath), dbName);
  final logo = File(p.join(dataDir, 'logo.png'));
  if (logo.existsSync()) await enc.addFile(logo, 'logo.png');
  final files = Directory(p.join(dataDir, 'files'));
  if (files.existsSync()) {
    for (final f in files.listSync().whereType<File>()) {
      await enc.addFile(f, 'files/${p.basename(f.path)}');
    }
  }
  final info = utf8.encode(infoJson);
  enc.addArchiveFile(ArchiveFile('backup.json', info.length, info));
  await enc.close();
}
