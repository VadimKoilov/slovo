import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../models/saved_word.dart';
import '../services/word_store.dart';
import '../theme.dart';
import '../widgets/note_block.dart';

/// Тренировка: флеш-карточки из сохранённых слов. Сторона и направление
/// карточки случайны; «Знаю» отмечает слово выученным, «Ещё учить»
/// возвращает карточку в конец колоды.
class PracticeScreen extends StatefulWidget {
  const PracticeScreen({
    super.key,
    required this.store,
    required this.onBrowse,
    this.rng,
  });

  final WordStore store;
  final VoidCallback onBrowse;

  /// Фиксированный генератор для детерминированных тестов.
  final Random? rng;

  @override
  State<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends State<PracticeScreen> {
  late final Random _rng = widget.rng ?? Random();

  List<SavedWord> _deck = [];
  List<bool> _frontIsEn = [];
  int _pos = 0;
  bool _revealed = false;
  bool _review = false; // сессия повторения выученных слов
  bool _finished = false;
  int _knownCount = 0;

  @override
  void initState() {
    super.initState();
    // Все вкладки живут в IndexedStack — тренировка может быть построена
    // ещё при пустом словаре. Слушаем хранилище: слово сохранили позже —
    // пересобираем колоду, если сессия не идёт.
    widget.store.addListener(_onStoreChanged);
    _start(review: false);
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _onStoreChanged() {
    if (_finished && _deck.isEmpty) {
      _start(review: _review);
    }
  }

  void _start({required bool review}) {
    final pool = review ? widget.store.learned : widget.store.toLearn;
    setState(() {
      _review = review;
      _deck = pool.toList()..shuffle(_rng);
      _frontIsEn = List.generate(_deck.length, (_) => _rng.nextBool());
      _pos = 0;
      _revealed = false;
      _finished = _deck.isEmpty;
      _knownCount = 0;
    });
  }

  SavedWord get _current => _deck[_pos];
  bool get _frontEn => _frontIsEn[_pos];
  String get _frontText => _frontEn ? _current.en : _current.ru;
  String get _backText => _frontEn ? _current.ru : _current.en;

  void _flip() => setState(() => _revealed = true);

  /// Сбой записи не роняет сессию: карточка уже переведена в памяти,
  /// а пользователю сообщаем, что прогресс мог не сохраниться.
  Future<void> _safeToggle(String id) async {
    try {
      await widget.store.toggleLearned(id);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Не удалось записать словарь — прогресс мог не сохраниться',
          ),
        ),
      );
    }
  }

  Future<void> _know() async {
    // Защита от двойного тапа: состояние сдвигаем синхронно, кнопки
    // скрываются сразу, повторный тап до перестройки дерева игнорируется.
    if (!_revealed) return;
    final id = _current.id;
    setState(() {
      _knownCount++;
      _pos++;
      _revealed = false;
      if (_pos >= _deck.length) _finished = true;
    });
    // Запись после перестройки: «Заново» во время записи не портит
    // сессию — идёт фиксация конкретного слова, а не положения в колоде.
    if (!_review) await _safeToggle(id);
  }

  Future<void> _dontKnow() async {
    if (!_revealed) return;
    final id = _current.id;
    final card = _deck.removeAt(_pos);
    final front = _frontIsEn.removeAt(_pos);
    _deck.add(card);
    _frontIsEn.add(front);
    setState(() => _revealed = false);
    if (_review) await _safeToggle(id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Inks.paper,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 30, 20, 32),
            child: _body(),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (widget.store.words.isEmpty) {
      return _EmptyCard(onBrowse: widget.onBrowse);
    }
    if (_finished && _deck.isEmpty) {
      return _AllLearnedCard(
        knownCount: _knownCount,
        onRepeat: () => _start(review: true),
        onBrowse: widget.onBrowse,
      );
    }
    if (_finished) {
      return _SessionCard(
        knownCount: _knownCount,
        onRepeat: () => _start(review: _review),
        onBrowse: widget.onBrowse,
      );
    }
    return _session();
  }

  Widget _session() {
    final total = _deck.length;
    final progress = _pos / total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Тренировка', style: Type.sectionTitle),
            const Spacer(),
            Flexible(
              child: Text(
                _review ? 'повторение выученных' : '${_pos + 1} из $total',
                style: Type.label,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            TextButton(
              onPressed: () => _start(review: _review),
              style: TextButton.styleFrom(
                foregroundColor: Inks.muted,
                textStyle: Type.button.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              child: const Text('Заново'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // Высота задана извне: FractionallySizedBox не работает
        // с неограниченной высотой родителя.
        SizedBox(
          height: 4,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Stack(
              children: [
                Container(width: double.infinity, color: Inks.ruled),
                AnimatedFractionallySizedBox(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOut,
                  widthFactor: progress,
                  heightFactor: 1,
                  alignment: Alignment.centerLeft,
                  child: Container(color: Inks.zachet),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: _flipCard(),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 44,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: !_revealed
                ? Center(
                    key: const ValueKey('hint'),
                    child: Text(
                      'Как это будет по-${_frontEn ? 'русски' : 'английски'}? Нажмите на карточку.',
                      style: Type.label,
                    ),
                  )
                : Row(
                    key: const ValueKey('buttons'),
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _dontKnow,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Inks.graphite,
                            side: const BorderSide(color: Inks.hairline),
                            textStyle: Type.button,
                          ),
                          child: const Text('Ещё учить'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: _know,
                          style: FilledButton.styleFrom(
                            backgroundColor: Inks.zachet,
                            foregroundColor: Colors.white,
                            textStyle: Type.button,
                          ),
                          child: const Text('Знаю'),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _flipCard() {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: Alignment.center,
        children: [...previousChildren, ?currentChild],
      ),
      transitionBuilder: (child, animation) {
        final rotation = Tween(begin: pi, end: 0.0).animate(animation);
        return AnimatedBuilder(
          animation: rotation,
          child: child,
          builder: (context, widget) {
            final isUnder = child.key != ValueKey<bool>(_revealed);
            final value = isUnder
                ? min(rotation.value, pi / 2)
                : rotation.value;
            return Transform(
              transform: Matrix4.rotationY(value),
              alignment: Alignment.center,
              child: widget,
            );
          },
        );
      },
      child: _cardFace(key: ValueKey<bool>(_revealed)),
    );
  }

  Widget _cardFace({required Key key}) {
    final revealed = _revealed;
    return NoteBlock(
      key: key,
      minHeight: 230,
      width: double.infinity,
      onTap: revealed ? null : _flip,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${_frontEn ? 'англ' : 'рус'} → ${_frontEn ? 'рус' : 'англ'}',
              style: Type.label.copyWith(fontSize: 11.5),
            ),
            const SizedBox(height: 14),
            Text(
              revealed ? _backText : _frontText,
              textAlign: TextAlign.center,
              style: Type.headword.copyWith(
                fontSize: 28,
                color: _frontEn
                    ? (revealed ? Inks.penRed : Inks.inkBlue)
                    : (revealed ? Inks.inkBlue : Inks.penRed),
              ),
            ),
            const SizedBox(height: 18),
            if (!revealed)
              Text(
                'нажмите, чтобы перевернуть',
                style: Type.label.copyWith(fontSize: 11.5),
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.onBrowse});

  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) {
    return NoteBlock(
      minHeight: 220,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Сначала сохраните слова',
              style: Type.headword.copyWith(fontSize: 20),
            ),
            const SizedBox(height: 8),
            Text(
              'Переведите что-нибудь в переводчике и сохраните —\nиз этих слов соберутся карточки.',
              style: Type.label,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onBrowse,
              icon: const Icon(Icons.translate, size: 16),
              label: const Text('Открыть переводчик'),
              style: FilledButton.styleFrom(
                backgroundColor: Inks.inkBlue,
                foregroundColor: Colors.white,
                textStyle: Type.button,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({
    required this.knownCount,
    required this.onRepeat,
    required this.onBrowse,
  });

  final int knownCount;
  final VoidCallback onRepeat;
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) {
    return NoteBlock(
      minHeight: 220,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Зачёт!',
              style: Type.headword.copyWith(fontSize: 26, color: Inks.zachet),
            ),
            const SizedBox(height: 8),
            Text('Отвечено верно: $knownCount', style: Type.body),
            const SizedBox(height: 18),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton(
                  onPressed: onBrowse,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Inks.graphite,
                    side: const BorderSide(color: Inks.hairline),
                    textStyle: Type.button,
                  ),
                  child: const Text('К переводчику'),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: onRepeat,
                  style: FilledButton.styleFrom(
                    backgroundColor: Inks.inkBlue,
                    foregroundColor: Colors.white,
                    textStyle: Type.button,
                  ),
                  child: const Text('Ещё раз'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AllLearnedCard extends StatelessWidget {
  const _AllLearnedCard({
    required this.knownCount,
    required this.onRepeat,
    required this.onBrowse,
  });

  final int knownCount;
  final VoidCallback onRepeat;
  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) {
    return NoteBlock(
      minHeight: 220,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Всё выучено — зачёт!',
              style: Type.headword.copyWith(fontSize: 24, color: Inks.zachet),
            ),
            const SizedBox(height: 8),
            Text(
              'Каждое слово отмечено зелёным. Можно повторить\nвыученные или пополнить словарь новыми словами.',
              style: Type.label,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton(
                  onPressed: onBrowse,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Inks.graphite,
                    side: const BorderSide(color: Inks.hairline),
                    textStyle: Type.button,
                  ),
                  child: const Text('К переводчику'),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: onRepeat,
                  style: FilledButton.styleFrom(
                    backgroundColor: Inks.zachet,
                    foregroundColor: Colors.white,
                    textStyle: Type.button,
                  ),
                  child: const Text('Повторить выученные'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
