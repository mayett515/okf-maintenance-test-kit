// Validates the OKF knowledge bundle in `knowledge/`.
//
// Usage:
//   dart run tool/okf/validate.dart [bundle-dir] [--warnings-as-errors]
//
// Exits 0 when the bundle is conformant, 1 otherwise. See `okf_validator.dart`
// for what is checked and why, and `knowledge/conventions/knowledge-bundle.md`
// for how the bundle is meant to be maintained.

import 'dart:io';

import 'okf_validator.dart';

String _toRepoRelative(String bundleRoot) {
  final cwd = Directory.current.path;
  final relative = repoRelativeBundleRoot(bundleRoot, workingDirectory: cwd);
  if (relative != null) return relative;

  // Reporting hundreds of false failures would be worse than refusing.
  stderr.writeln(
    'error: bundle directory `$bundleRoot` is outside the working directory '
    '`$cwd`, so references to repository files cannot be resolved; run from '
    'the repository root or pass a relative path',
  );
  exit(1);
}

/// Flags this CLI understands. Anything else is rejected rather than ignored:
/// an unrecognised `--flag` used to be filtered out of the positional list and
/// then never looked at, so a near-miss like `--warnings-as-error` silently ran
/// in non-strict mode and reported a clean bundle that had not been checked
/// strictly at all.
const _knownFlags = {'--warnings-as-errors', '--check-blob-urls'}; // TRIAL: second flag

/// TRIAL: `--optional-key=<name>` may be given more than once.
const _optionalKeyPrefix = '--optional-key=';

const _usage = '''
Validates the OKF knowledge bundle.

Usage: dart run tool/okf/validate.dart [bundle-dir] [--warnings-as-errors]

  bundle-dir             Defaults to `knowledge`.
  --warnings-as-errors   Exit non-zero on warnings too.
  --optional-key=<name>  TRIAL. Do not require this house key (repeatable).
  --check-blob-urls      TRIAL. Read forge blob URLs as references into this
                         repository and fail when the path does not exist.

Exits 0 when the bundle is conformant, 1 otherwise.''';

void main(List<String> args) {
  if (args.contains('--help') || args.contains('-h')) {
    stdout.writeln(_usage);
    return;
  }
  final positional = args.where((a) => !a.startsWith('--')).toList();
  final unknown = args.where(
    (a) =>
        a.startsWith('--') &&
        !_knownFlags.contains(a) &&
        !a.startsWith(_optionalKeyPrefix),
  );
  final optionalKeys = args
      .where((a) => a.startsWith(_optionalKeyPrefix))
      .map((a) => a.substring(_optionalKeyPrefix.length))
      .where((k) => k.isNotEmpty)
      .toSet();
  final checkBlobUrls = args.contains('--check-blob-urls');
  if (unknown.isNotEmpty) {
    stderr.writeln(
      'error: unknown flag(s) ${unknown.join(', ')}; supported: '
      '${_knownFlags.join(', ')}',
    );
    exit(1);
  }
  final strict = args.contains('--warnings-as-errors');
  final bundleRoot = _toRepoRelative(
    positional.isEmpty ? 'knowledge' : positional.first,
  );

  final bundleDir = Directory(bundleRoot);
  if (!bundleDir.existsSync()) {
    stderr.writeln('error: bundle directory `$bundleRoot` does not exist');
    exit(1);
  }

  final files = <String, String>{};
  for (final entity in bundleDir.listSync(recursive: true)) {
    if (entity is! File) continue;
    final relative = entity.path
        .substring(bundleDir.path.length)
        .replaceAll(r'\', '/')
        .replaceFirst(RegExp('^/'), '');
    files[relative] = entity.path.endsWith('.md')
        ? entity.readAsStringSync()
        : '';
  }

  final result = validateBundle(
    files,
    today: DateTime.now(),
    optionalHouseKeys: optionalKeys,
  );
  final repoIssues = validateRepoReferences(
    files: files,
    bundleRoot: bundleRoot,
    repoFileExists: (path) =>
        File(path).existsSync() || Directory(path).existsSync(),
    checkBlobUrls: checkBlobUrls,
  );

  final issues = [...result.issues, ...repoIssues]
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final issue in issues) {
    (issue.isError ? stderr : stdout).writeln('$bundleRoot/$issue');
  }

  final errorCount = issues.where((i) => i.isError).length;
  final warningCount = issues.length - errorCount;
  stdout
    ..writeln()
    ..writeln(
      'OKF ${declaredOkfVersion(files)}: checked ${result.conceptCount} concepts in '
      '$bundleRoot/ — $errorCount error(s), $warningCount warning(s)',
    );

  if (errorCount > 0 || (strict && warningCount > 0)) exit(1);
}
