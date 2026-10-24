/// Minimal structured form of a bundled legal document.
///
/// The app ships its policy as plain markdown but deliberately avoids a
/// markdown dependency: only headings, bullets and paragraphs are used, so a
/// small parser keeps the rendered output predictable and easy to test.
library;

sealed class LegalBlock {
  const LegalBlock();
}

final class LegalHeading extends LegalBlock {
  const LegalHeading(this.text, {required this.level});

  final String text;

  /// 1 for `#`, 2 for `##`.
  final int level;
}

final class LegalParagraph extends LegalBlock {
  const LegalParagraph(this.text);

  final String text;
}

final class LegalBullet extends LegalBlock {
  const LegalBullet(this.text);

  final String text;
}

/// Parses the supported subset of markdown into renderable blocks.
///
/// Consecutive plain lines are joined into one paragraph so that wrapped source
/// text still reads as a single block. Unsupported markdown syntax is rendered
/// as literal text rather than dropped, so no clause can silently disappear.
List<LegalBlock> parseLegalDocument(String source) {
  final blocks = <LegalBlock>[];
  final paragraph = StringBuffer();

  void flushParagraph() {
    if (paragraph.isEmpty) return;
    blocks.add(LegalParagraph(paragraph.toString()));
    paragraph.clear();
  }

  for (final rawLine in source.split('\n')) {
    final line = rawLine.trimRight();
    final trimmed = line.trim();

    if (trimmed.isEmpty) {
      flushParagraph();
      continue;
    }

    if (trimmed.startsWith('## ')) {
      flushParagraph();
      blocks.add(LegalHeading(trimmed.substring(3).trim(), level: 2));
      continue;
    }

    if (trimmed.startsWith('# ')) {
      flushParagraph();
      blocks.add(LegalHeading(trimmed.substring(2).trim(), level: 1));
      continue;
    }

    if (trimmed.startsWith('- ')) {
      flushParagraph();
      blocks.add(LegalBullet(trimmed.substring(2).trim()));
      continue;
    }

    if (paragraph.isNotEmpty) paragraph.write(' ');
    paragraph.write(trimmed);
  }

  flushParagraph();
  return blocks;
}
