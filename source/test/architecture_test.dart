import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('application library imports are acyclic', () {
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .map((file) => p.normalize(file.path))
        .toSet();

    final graph = <String, Set<String>>{};
    final importPattern = RegExp(r'''^\s*import\s+['"]([^'"]+)['"]''', multiLine: true);

    String? resolveImport(String from, String uri) {
      if (uri.startsWith('package:abdulmalik_erp/')) {
        return p.normalize(p.join('lib', uri.substring('package:abdulmalik_erp/'.length)));
      }
      if (uri.startsWith('.')) {
        return p.normalize(p.join(p.dirname(from), uri));
      }
      return null;
    }

    for (final file in files) {
      final source = File(file).readAsStringSync();
      final dependencies = <String>{};
      for (final match in importPattern.allMatches(source)) {
        final target = resolveImport(file, match.group(1)!);
        if (target != null && files.contains(target)) dependencies.add(target);
      }
      graph[file] = dependencies;
    }

    final active = <String>[];
    final complete = <String>{};
    final cycles = <String>[];

    void visit(String node) {
      if (complete.contains(node)) return;
      final activeIndex = active.indexOf(node);
      if (activeIndex >= 0) {
        cycles.add([...active.sublist(activeIndex), node].join(' -> '));
        return;
      }
      active.add(node);
      for (final dependency in graph[node] ?? const <String>{}) {
        visit(dependency);
      }
      active.removeLast();
      complete.add(node);
    }

    for (final file in files) {
      visit(file);
    }

    expect(cycles, isEmpty, reason: 'Cyclic Dart imports: ${cycles.join('; ')}');
  });

  test('UI and widget libraries do not import SQLite persistence directly', () {
    final roots = [
      Directory('lib/src/features'),
      Directory('lib/src/widgets'),
    ];
    final violations = <String>[];
    for (final root in roots) {
      for (final entity in root.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final source = entity.readAsStringSync();
        if (RegExp(r'''import\s+['"](?:package:sqlite3/sqlite3\.dart|[^'"]*/server/db\.dart)['"]''')
            .hasMatch(source)) {
          violations.add(entity.path);
        }
      }
    }
    expect(violations, isEmpty, reason: 'UI persistence imports: ${violations.join(', ')}');
  });

  test('every declared API route has an explicit authentication boundary', () {
    final routeFiles = [
      'lib/src/server/api_server.dart',
      'lib/src/server/backup_service.dart',
      'lib/src/server/routes_accounting.dart',
      'lib/src/server/routes_customers.dart',
      'lib/src/server/routes_inventory.dart',
      'lib/src/server/routes_license.dart',
      'lib/src/server/routes_org.dart',
      'lib/src/server/routes_pos.dart',
      'lib/src/server/routes_reports.dart',
      'lib/src/server/routes_retail.dart',
      'lib/src/server/routes_services.dart',
      'lib/src/server/routes_shop.dart',
      'lib/src/server/routes_stock.dart',
    ];
    final routePattern = RegExp(
      r"\\b(?:r|router)\\.(get|post|put|patch|delete)\\s*\\(\\s*(?:'([^']+)'|\\"([^\\"]+)\\")\\s*,\\s*([A-Za-z_]\\w*)",
      multiLine: true,
    );
    const publicRoutes = {
      'GET /api/info',
      'POST /api/setup',
      'POST /api/auth/login',
    };
    const websocketRoutes = {'GET /api/ws'};
    final violations = <String>[];
    var routeCount = 0;

    for (final path in routeFiles) {
      final source = File(path).readAsStringSync();
      for (final match in routePattern.allMatches(source)) {
        routeCount++;
        final method = match.group(1)!.toUpperCase();
        final route = match.group(2) ?? match.group(3)!;
        final handler = match.group(4)!;
        final key = '$method $route';
        if (publicRoutes.contains(key)) {
          if (handler != '_public') violations.add('$key must use _public');
        } else if (websocketRoutes.contains(key)) {
          if (handler != '_webSocket') violations.add('$key must use the websocket handler');
        } else if (handler != '_authed') {
          violations.add('$key uses $handler instead of _authed');
        }
      }
    }

    expect(routeCount, greaterThan(80), reason: 'The API route scan unexpectedly found too few routes');
    expect(violations, isEmpty, reason: violations.join('; '));
  });

}
