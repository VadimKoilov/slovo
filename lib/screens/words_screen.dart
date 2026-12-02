import 'package:material_ui/material_ui.dart';

import '../models/saved_word.dart';
import '../services/word_store.dart';
import '../theme.dart';
import '../widgets/note_block.dart';

/// Список сохранённых слов: поиск, отметка «выучено», удаление.
/// Разделы «Учить» и «Выучено» — строки лежат прямо на линовке листа.
class WordsScreen extends StatefulWidget {
  const WordsScreen({super.key, required this.store});

  final WordStore store;

  @override
  State<WordsScreen> createState() => _WordsScreenState();
}

class _WordsScreenState extends State<WordsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final all = store.words;
    final q = _query.trim().toLowerCase();
    List<SavedWord> match(List<SavedWord> list) => q.isEmpty
        ? list
        : list
              .where(
                (w) =>
                    w.en.toLowerCase().contains(q) ||
                    w.ru.toLowerCase().contains(q),
              )
              .toList();

    return Scaffold(
      backgroundColor: Inks.paper,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 30, 20, 44),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('Слова', style: Type.sectionTitle),
                  const Spacer(),
                  Flexible(
                    child: Text(
                      '${all.length} в словаре · ${store.learned.length} выучено',
                      style: Type.label,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              TextField(
                onChanged: (v) => setState(() => _query = v),
                style: Type.body,
                cursorColor: Inks.inkBlue,
                decoration: InputDecoration(
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: Inks.muted,
                  ),
                  hintText: 'Поиск по списку',
                  hintStyle: Type.body.copyWith(color: Inks.muted),
                  isDense: true,
                  filled: true,
                  fillColor: Inks.block,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Inks.hairline),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Inks.hairline),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Inks.inkBlue),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              if (all.isEmpty)
                _emptyState()
              else if (match(store.toLearn).isEmpty &&
                  match(store.learned).isEmpty)
                _noResults()
              else ...[
                ..._section('Учить', match(store.toLearn)),
                const SizedBox(height: 18),
                ..._section('Выучено', match(store.learned)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _noResults() {
    return NoteBlock(
      minHeight: 160,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Ничего не найдено',
              style: Type.headword.copyWith(fontSize: 18),
            ),
            const SizedBox(height: 6),
            Text(
              'Поиск идёт по английскому и русскому — проверьте запрос.',
              style: Type.label,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState() {
    return NoteBlock(
      minHeight: 190,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Пока пусто', style: Type.headword.copyWith(fontSize: 20)),
            const SizedBox(height: 8),
            Text(
              'Переведите слово или фразу и нажмите «Сохранить» —\nкарточки для тренировки появятся здесь.',
              style: Type.label,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _section(String title, List<SavedWord> list) {
    if (list.isEmpty) return [];
    return [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text(
          '$title — ${list.length}',
          style: Type.body.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      NoteBlock(
        padding: const EdgeInsets.fromLTRB(32, 4, 12, 4),
        child: Column(
          children: [
            for (final w in list) _WordRow(word: w, store: widget.store),
          ],
        ),
      ),
    ];
  }
}

class _WordRow extends StatelessWidget {
  const _WordRow({required this.word, required this.store});

  final SavedWord word;
  final WordStore store;

  Future<void> _remove(BuildContext context, SavedWord word) async {
    SavedWord? removed;
    try {
      removed = await store.remove(word.id);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Не удалось записать словарь — слово не удалено'),
        ),
      );
      return;
    }
    if (removed == null || !context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('«${removed.en}» удалено'),
          action: SnackBarAction(
            label: 'Вернуть',
            onPressed: () async {
              try {
                await store.restore(removed!);
              } catch (_) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Не удалось записать словарь — слово пропало',
                    ),
                  ),
                );
              }
            },
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(word.en, style: Type.entrySmall),
                const SizedBox(height: 1),
                Text(word.ru, style: Type.entrySub),
              ],
            ),
          ),
          IconButton(
            onPressed: () async {
              try {
                await store.toggleLearned(word.id);
              } catch (_) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Не удалось записать словарь')),
                );
              }
            },
            tooltip: word.learned ? 'Вернуть в учение' : 'Выучено',
            icon: Icon(
              word.learned
                  ? Icons.check_circle_rounded
                  : Icons.check_circle_outline_rounded,
              size: 19,
              color: word.learned ? Inks.zachet : Inks.muted,
            ),
          ),
          IconButton(
            onPressed: () => _remove(context, word),
            tooltip: 'Удалить',
            icon: const Icon(
              Icons.delete_outline_rounded,
              size: 18,
              color: Inks.muted,
            ),
          ),
        ],
      ),
    );
  }
}
