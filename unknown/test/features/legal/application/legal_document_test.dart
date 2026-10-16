import 'package:flutter_test/flutter_test.dart';
import 'package:unknown/features/legal/application/legal_document.dart';

void main() {
  group('parseLegalDocument', () {
    test('separates headings, bullets and paragraphs', () {
      final blocks = parseLegalDocument(
        '# Privacy Policy\n'
        '\n'
        '## Data we collect\n'
        '\n'
        '- Your phone number\n'
        '- Your name\n'
        '\n'
        'We do not sell your data.\n',
      );

      expect(blocks, hasLength(5));
      expect(
        blocks[0],
        isA<LegalHeading>()
            .having((b) => b.text, 'text', 'Privacy Policy')
            .having((b) => b.level, 'level', 1),
      );
      expect(
        blocks[1],
        isA<LegalHeading>()
            .having((b) => b.text, 'text', 'Data we collect')
            .having((b) => b.level, 'level', 2),
      );
      expect(
        blocks[2],
        isA<LegalBullet>().having((b) => b.text, 'text', 'Your phone number'),
      );
      expect(
        blocks[3],
        isA<LegalBullet>().having((b) => b.text, 'text', 'Your name'),
      );
      expect(
        blocks[4],
        isA<LegalParagraph>().having(
          (b) => b.text,
          'text',
          'We do not sell your data.',
        ),
      );
    });

    test('joins wrapped source lines into a single paragraph', () {
      final blocks = parseLegalDocument('one\ntwo\nthree\n');

      expect(blocks, hasLength(1));
      expect(
        blocks.single,
        isA<LegalParagraph>().having((b) => b.text, 'text', 'one two three'),
      );
    });

    test(
      'keeps unsupported markdown as literal text rather than dropping it',
      () {
        final blocks = parseLegalDocument('> a quoted clause\n');

        expect(blocks, hasLength(1));
        expect(
          blocks.single,
          isA<LegalParagraph>().having(
            (b) => b.text,
            'text',
            '> a quoted clause',
          ),
        );
      },
    );

    test('ignores blank lines and trailing whitespace', () {
      final blocks = parseLegalDocument('\n\n# Title   \n\n\n');

      expect(blocks, hasLength(1));
      expect(
        blocks.single,
        isA<LegalHeading>().having((b) => b.text, 'text', 'Title'),
      );
    });

    test('an empty document produces no blocks', () {
      expect(parseLegalDocument(''), isEmpty);
      expect(parseLegalDocument('\n  \n'), isEmpty);
    });
  });
}
