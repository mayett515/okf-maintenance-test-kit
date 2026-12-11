// Tests for the OKF 0.3 extension.
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/okf/okf_validator.dart';

String _concept({String staleAfter = '2027-01-31', String lastModified = ''}) =>
    '''
---
type: Feature Module
title: Speech
description: Audio capture.
resource: ../../lib/features/speech
tags: [speech]
status: stable
generated: { by: claude-code/opus-5, at: 2026-07-25T22:30:00Z }
stale_after: $staleAfter
sources:
  - id: src
    resource: https://example.com/src
$lastModified---

Body.
''';

Map<String, String> _bundle(
  String concept, {
  String version = '0.3',
  String indexExtra = '',
  Map<String, String> extra = const {},
}) => {
  'index.md':
      '---\nokf_version: "$version"\n$indexExtra---\n\n# Root\n\n* [Speech](features/speech.md) - x\n',
  'features/speech.md': concept,
  ...extra,
};

List<String> _errors(OkfValidationResult r) =>
    r.errors.map((i) => i.message).toList();

void main() {
  final today = DateTime.utc(2026, 12, 11, 12);

  group('version', () {
    test('a bundle that declares 0.3 is accepted', () {
      final result = validateBundle(_bundle(_concept()), today: today);
      expect(_errors(result), isEmpty);
      expect(declaredOkfVersion(_bundle(_concept())), '0.3');
    });

    test('a bundle that declares 0.2 is still accepted', () {
      final result = validateBundle(
        _bundle(_concept(), version: '0.2'),
        today: today,
      );
      expect(_errors(result), isEmpty);
    });

    test('an unknown version is still rejected', () {
      final result = validateBundle(
        _bundle(_concept(), version: '0.9'),
        today: today,
      );
      expect(_errors(result).single, contains('implements 0.2 and 0.3'));
    });
  });

  group('root index metadata (§8.1)', () {
    const metadata =
        'title: Bundle\ndescription: What it covers.\nlicense: CC-BY-4.0\nx-team-note: "kept"\n';

    test('0.3 allows title, description, license and extension keys', () {
      final result = validateBundle(
        _bundle(_concept(), indexExtra: metadata),
        today: today,
      );
      expect(_errors(result), isEmpty);
    });

    test('0.3 still rejects an unknown key', () {
      final result = validateBundle(
        _bundle(_concept(), indexExtra: 'owner: someone\n'),
        today: today,
      );
      expect(_errors(result).single, contains('found owner'));
    });

    test('0.2 keeps rejecting the same metadata', () {
      final result = validateBundle(
        _bundle(_concept(), version: '0.2', indexExtra: metadata),
        today: today,
      );
      expect(_errors(result).single, contains('may only declare'));
    });
  });

  group('stale_after (§5, §5.5)', () {
    test('0.3 accepts a date-time with an offset', () {
      for (final value in [
        '"2027-03-10T00:00:00Z"',
        '2027-03-10T00:00:00Z',
        '"2027-03-10T08:30:00+01:00"',
      ]) {
        final result = validateBundle(
          _bundle(_concept(staleAfter: value)),
          today: today,
        );
        expect(_errors(result), isEmpty, reason: value);
      }
    });

    test('0.2 keeps rejecting a date-time', () {
      final result = validateBundle(
        _bundle(_concept(staleAfter: '"2027-03-10T00:00:00Z"'), version: '0.2'),
        today: today,
      );
      expect(_errors(result).single, contains('must be an absolute'));
    });

    test('0.3 rejects a date-time without an offset and an impossible date', () {
      for (final value in ['"2027-03-10T00:00:00"', '2027-02-30', 'soon']) {
        final result = validateBundle(
          _bundle(_concept(staleAfter: value)),
          today: today,
        );
        expect(_errors(result).single, contains('`stale_after` must be'), reason: value);
      }
    });

    test('0.3: a date-time that has passed is an error', () {
      final result = validateBundle(
        _bundle(_concept(staleAfter: '"2026-12-11T11:59:59Z"')),
        today: today,
      );
      expect(_errors(result).single, contains('passed on'));
    });

    test('0.3: a date-time later the same day is not yet stale', () {
      final result = validateBundle(
        _bundle(_concept(staleAfter: '"2026-12-11T12:00:01Z"')),
        today: today,
      );
      expect(_errors(result), isEmpty);
      expect(result.warnings.single.message, contains('day(s) away'));
    });

    test('0.3: a date-only value is stale from the start of that day', () {
      final result = validateBundle(
        _bundle(_concept(staleAfter: '2026-12-11')),
        today: today,
      );
      expect(_errors(result).single, contains('passed on'));
    });

    test('0.2: a date-only value is not stale on that day (unchanged)', () {
      final result = validateBundle(
        _bundle(_concept(staleAfter: '2026-12-11'), version: '0.2'),
        today: today,
      );
      expect(_errors(result), isEmpty);
    });

    test('0.3 warns inside the 14-day window and is quiet outside it', () {
      final near = validateBundle(
        _bundle(_concept(staleAfter: '"2026-12-20T00:00:00Z"')),
        today: today,
      );
      expect(near.warnings.single.message, contains('day(s) away'));
      final far = validateBundle(
        _bundle(_concept(staleAfter: '"2027-03-10T00:00:00Z"')),
        today: today,
      );
      expect(far.warnings, isEmpty);
    });
  });

  group('sources[].last_modified (§5)', () {
    test('0.3 accepts a date-time, 0.2 does not', () {
      const line = '    last_modified: "2026-04-02T00:00:00Z"\n';
      final v03 = validateBundle(
        _bundle(_concept(lastModified: line)),
        today: today,
      );
      expect(_errors(v03), isEmpty);
      final v02 = validateBundle(
        _bundle(_concept(lastModified: line), version: '0.2'),
        today: today,
      );
      expect(_errors(v02).single, contains('last_modified'));
    });
  });

  group('files that are not concepts (§3.2)', () {
    test('0.3: a .md file without frontmatter is a warning, not an error', () {
      final result = validateBundle(
        _bundle(_concept(), extra: {'notes/readme.md': '# Notes\n'}),
        today: today,
      );
      expect(_errors(result), isEmpty);
      expect(result.warnings.single.message, contains('not a concept'));
    });

    test('0.2 keeps it an error', () {
      final result = validateBundle(
        _bundle(
          _concept(),
          version: '0.2',
          extra: {'notes/readme.md': '# Notes\n'},
        ),
        today: today,
      );
      expect(_errors(result).single, contains('no YAML frontmatter'));
    });
  });

  group('optional house keys (trial switch)', () {
    const noResource = '''
---
type: Feature Module
title: Speech
description: Audio capture.
tags: [speech]
status: stable
generated: { by: claude-code/opus-5, at: 2026-07-25T22:30:00Z }
stale_after: 2027-01-31
sources:
  - id: src
    resource: https://example.com/src
---

Body.
''';

    test('without the switch a missing resource stays an error', () {
      final result = validateBundle(_bundle(noResource), today: today);
      expect(_errors(result).single, contains('missing `resource`'));
    });

    test('with the switch a missing resource is accepted', () {
      final result = validateBundle(
        _bundle(noResource),
        today: today,
        optionalHouseKeys: {'resource'},
      );
      expect(_errors(result), isEmpty);
    });

    test('the switch does not excuse an empty value or another key', () {
      final empty = noResource.replaceFirst('tags: [speech]', 'tags: [speech]\nresource:');
      final result = validateBundle(
        _bundle(empty),
        today: today,
        optionalHouseKeys: {'resource'},
      );
      expect(_errors(result).single, contains('`resource` is empty'));
      final noTags = noResource.replaceFirst('tags: [speech]\n', '');
      final other = validateBundle(
        _bundle(noTags),
        today: today,
        optionalHouseKeys: {'resource'},
      );
      expect(_errors(other).single, contains('missing `tags`'));
    });
  });

  group('forge blob URLs as repository references (trial switch)', () {
    String conceptCiting(String url) => '''
---
type: Feature Module
title: Speech
description: Audio capture.
resource: ../../lib/features/speech
tags: [speech]
status: stable
generated: { by: claude-code/opus-5, at: 2026-07-25T22:30:00Z }
stale_after: 2027-01-31
sources:
  - id: src
    resource: $url
---

Body.
''';
    const existing = {'lib/features/speech', 'lib/a.dart', 'app/[id].tsx'};
    List<String> check(String url, {bool on = true}) => validateRepoReferences(
      files: _bundle(conceptCiting(url)),
      bundleRoot: 'knowledge',
      repoFileExists: existing.contains,
      checkBlobUrls: on,
    ).map((i) => i.message).toList();

    test('repoPathOfBlobUrl reads GitHub and GitLab forms', () {
      expect(
        repoPathOfBlobUrl('https://github.com/o/r/blob/abc123/lib/a.dart'),
        'lib/a.dart',
      );
      expect(
        repoPathOfBlobUrl('https://gitlab.example.com/g/sub/p/-/blob/main/lib/a.dart#L3'),
        'lib/a.dart',
      );
      expect(repoPathOfBlobUrl('https://example.com/docs/page'), isNull);
    });

    test('off by default: a URL is not checked', () {
      expect(check('https://github.com/o/r/blob/abc/lib/gone.dart', on: false), isEmpty);
    });

    test('on: an existing path passes, a missing one is an error', () {
      expect(check('https://github.com/o/r/blob/abc/lib/a.dart'), isEmpty);
      expect(
        check('https://github.com/o/r/blob/abc/lib/gone.dart').single,
        contains('points at `lib/gone.dart`'),
      );
    });

    test('on: a URL-encoded path is decoded before the check', () {
      expect(check('https://github.com/o/r/blob/abc/app/%5Bid%5D.tsx'), isEmpty);
    });

    test('on: a path that climbs out of the repository is an error', () {
      expect(
        check('https://github.com/o/r/blob/abc/../docs/x.md').single,
        contains('outside the repository'),
      );
    });

    test('on: a URL that is not a blob URL is left alone', () {
      expect(check('https://example.com/spec'), isEmpty);
    });
  });
}
