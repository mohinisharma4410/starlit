import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// privacy | terms | guidelines
enum LegalDoc {
  privacy('Privacy policy', 'assets/legal/privacy.md'),
  terms('Terms of use', 'assets/legal/terms.md'),
  guidelines('Community guidelines', 'assets/legal/guidelines.md');

  const LegalDoc(this.title, this.asset);
  final String title;
  final String asset;
}

/// The text of a legal document. Overridden in tests.
final legalTextProvider = FutureProvider.family<String, LegalDoc>((ref, doc) => rootBundle.loadString(doc.asset));

/// Shows one of the bundled legal documents (simple Markdown: headings, bullets, paragraphs).
class LegalScreen extends ConsumerWidget {
  const LegalScreen({super.key, required this.doc});
  final LegalDoc doc;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = ref.watch(legalTextProvider(doc));
    return Scaffold(
      appBar: AppBar(title: Text(doc.title)),
      body: text.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => const Center(child: Text("Couldn't open this document.")),
        data: (md) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [for (final block in markdownBlocks(md)) _Block(block)],
        ),
      ),
    );
  }
}

typedef MdBlock = ({String kind, String text});

/// Splits simple Markdown into h1/h2/h3/bullet/p blocks; `**bold**` markers are dropped.
List<MdBlock> markdownBlocks(String md) {
  final out = <MdBlock>[];
  final para = <String>[];
  void flush() {
    if (para.isNotEmpty) out.add((kind: 'p', text: para.join(' ')));
    para.clear();
  }

  for (final raw in md.split('\n')) {
    final line = raw.trimRight().replaceAll('**', '');
    final t = line.trimLeft();
    if (t.isEmpty || t.startsWith('<!--')) {
      flush();
    } else if (t.startsWith('### ')) {
      flush();
      out.add((kind: 'h3', text: t.substring(4)));
    } else if (t.startsWith('## ')) {
      flush();
      out.add((kind: 'h2', text: t.substring(3)));
    } else if (t.startsWith('# ')) {
      flush();
      out.add((kind: 'h1', text: t.substring(2)));
    } else if (t.startsWith('- ') || t.startsWith('* ')) {
      flush();
      out.add((kind: 'li', text: t.substring(2)));
    } else {
      para.add(t);
    }
  }
  flush();
  return out;
}

class _Block extends StatelessWidget {
  const _Block(this.block);
  final MdBlock block;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return switch (block.kind) {
      'h1' => Padding(padding: const EdgeInsets.only(top: 8, bottom: 8), child: Text(block.text, style: t.headlineSmall)),
      'h2' => Padding(padding: const EdgeInsets.only(top: 16, bottom: 6), child: Text(block.text, style: t.titleLarge)),
      'h3' => Padding(padding: const EdgeInsets.only(top: 12, bottom: 4), child: Text(block.text, style: t.titleMedium)),
      'li' => Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [const Text('•  '), Expanded(child: Text(block.text, style: t.bodyLarge))],
          ),
        ),
      _ => Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(block.text, style: t.bodyLarge)),
    };
  }
}
