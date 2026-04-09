import 'dart:io';

void main() {
  final docsDir = Directory('${Directory.current.path}/docs/policies');
  final outputDir = Directory('${Directory.current.path}/assets/policies');

  final mappings = <String, String>{
    'privacy-policy.md': 'privacy-policy.md',
    'terms-and-conditions.md': 'terms-and-conditions.md',
    'community-guidelines.md': 'community-guidelines.md',
    'data-and-account-deletion.md': 'data-and-account-deletion.md',
  };

  if (!docsDir.existsSync()) {
    stderr.writeln('Docs directory not found: ${docsDir.path}');
    exitCode = 1;
    return;
  }

  if (!outputDir.existsSync()) {
    outputDir.createSync(recursive: true);
  }

  var copied = 0;
  var unchanged = 0;
  for (final entry in mappings.entries) {
    final source = File('${docsDir.path}/${entry.key}');
    final target = File('${outputDir.path}/${entry.value}');
    if (!source.existsSync()) {
      stderr.writeln('Missing source policy file: ${source.path}');
      exitCode = 1;
      return;
    }
    final sourceContent = source.readAsStringSync();
    final targetContent = target.existsSync() ? target.readAsStringSync() : null;
    if (targetContent == sourceContent) {
      unchanged++;
      continue;
    }
    target.writeAsStringSync(sourceContent);
    copied++;
    stdout.writeln('Synced ${entry.key} -> assets/policies/${entry.value}');
  }

  stdout.writeln(
    'Policy docs sync completed. updated=$copied unchanged=$unchanged',
  );
}
