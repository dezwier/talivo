// ignore_for_file: avoid_print
// Verifies all app_*.arb files have the same message keys as app_en.arb.
// Run from app dir: dart run tool/arb_key_parity_check.dart

import 'dart:convert';
import 'dart:io';

void main() {
  final l10nDir = Directory('lib/src/l10n');
  final template = File('${l10nDir.path}/app_en.arb');
  final templateData =
      jsonDecode(template.readAsStringSync()) as Map<String, dynamic>;

  final templateKeys = templateData.keys
      .where((k) => !k.startsWith('@'))
      .where((k) => k != '@@locale')
      .toSet();

  final templateMeta = templateData.keys
      .where((k) => k.startsWith('@') && k != '@@locale')
      .toSet();

  var failed = false;
  for (final entity in l10nDir.listSync()) {
    if (entity is! File || !entity.path.endsWith('.arb')) continue;
    if (entity.path.endsWith('app_en.arb')) continue;

    final data =
        jsonDecode(entity.readAsStringSync()) as Map<String, dynamic>;
    final keys = data.keys
        .where((k) => !k.startsWith('@'))
        .where((k) => k != '@@locale')
        .toSet();
    final meta = data.keys
        .where((k) => k.startsWith('@') && k != '@@locale')
        .toSet();

    final missing = templateKeys.difference(keys);
    final extra = keys.difference(templateKeys);
    final missingMeta = templateMeta.difference(meta);

    if (missing.isNotEmpty || extra.isNotEmpty || missingMeta.isNotEmpty) {
      failed = true;
      print('${entity.path}:');
      if (missing.isNotEmpty) {
        print('  missing keys (${missing.length}): ${missing.take(5).join(', ')}...');
      }
      if (extra.isNotEmpty) {
        print('  extra keys (${extra.length}): ${extra.take(5).join(', ')}...');
      }
      if (missingMeta.isNotEmpty) {
        print('  missing @metadata (${missingMeta.length})');
      }
    }
  }

  if (failed) {
    print('ARB key parity check FAILED');
    exit(1);
  }
  print(
    'ARB key parity OK (${templateKeys.length} keys, ${templateMeta.length} metadata blocks)',
  );
}
