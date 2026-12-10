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
}
