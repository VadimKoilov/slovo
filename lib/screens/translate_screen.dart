import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/local_engine.dart';
import '../services/settings.dart';
import '../services/translator.dart';
import '../services/word_store.dart';
import '../theme.dart';
import '../widgets/note_block.dart';

/// Экран переводчика: два движка — локальная нейросеть на устройстве
/// (мгновенно и офлайн) и онлайн (со словарными вариантами). Направление
/// определяется по языку ввода, перевод можно сохранить.
class TranslateScreen extends StatefulWidget {
  const TranslateScreen({
    super.key,
    required this.store,
    required this.settings,
  });

  final WordStore store;
  final Settings settings;

  @override
  State<TranslateScreen> createState() => _TranslateScreenState();
}

class _TranslateScreenState extends State<TranslateScreen> {
  final _controller = TextEditingController();
  final _local = LocalEngine();
  Timer? _debounce;

  /// 'local' | 'online' — выбор читается из настроек при старте.
  late String _mode = widget.settings.engineMode;

  String? _pinnedFrom; // закреплённый язык ввода; null — авто
  Translation? _result;
  String? _displayOverride; // выбранный вариант из словаря или своя правка
  final _editController = TextEditingController();
  bool _editing = false;
  bool _loading = false;
  String? _error;
  String _requestedText = '';

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _editController.dispose();
    super.dispose();
  }

  String get _from {
    if (_pinnedFrom != null) return _pinnedFrom!;
    return TranslatorService.looksRussian(_controller.text) ? 'ru' : 'en';
  }

  String get _to => _from == 'en' ? 'ru' : 'en';

  String get _output => _displayOverride ?? _result?.output ?? '';

  void _onChanged() {
    _debounce?.cancel();
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() {
        _result = null;
        _error = null;
        _loading = false;
        _displayOverride = null;
        _pinnedFrom = null;
        _requestedText = '';
      });
      return;
    }
    setState(() {}); // обновить чип направления
    _debounce = Timer(const Duration(milliseconds: 550), () {
      _translate(text);
    });
  }

  Future<void> _translate(String text) async {
    // Режим и направление фиксируются на момент запроса: если пользователь
    // переключил «локально ↔ онлайн» или поменял направление, пока запрос
    // летел, его ответ устарел — как и ответ по другому тексту.
    final modeAtRequest = _mode;
    final fromAtRequest = _from;
    final toAtRequest = _to;
    setState(() {
      _loading = true;
      _error = null;
      // Правка относится к прежнему результату: любой новый запрос
      // (ввод, режим, направление) закрывает её единой точкой.
      _editing = false;
      _requestedText = text;
    });
    try {
      final Translation t;
      if (modeAtRequest == 'local') {
        final output = await _local.translate(
          text,
          from: fromAtRequest,
          to: toAtRequest,
        );
        t = Translation(
          input: text,
          output: output,
          from: fromAtRequest,
          to: toAtRequest,
          dict: const [],
        );
      } else {
        t = await TranslatorService.translate(
          text,
          from: fromAtRequest,
          to: toAtRequest,
        );
      }
      if (!mounted ||
          _controller.text.trim() != text ||
          _from != fromAtRequest ||
          _mode != modeAtRequest) {
        return; // устаревший ответ
      }
      setState(() {
        _result = t;
        _loading = false;
        _displayOverride = null;
      });
    } catch (e) {
      if (!mounted ||
          _controller.text.trim() != text ||
          _from != fromAtRequest ||
          _mode != modeAtRequest) {
        return;
      }
      setState(() {
        _error = e.toString().contains('HTTP 429')
            ? 'Переводчик просит подождать: слишком много запросов'
            : modeAtRequest == 'local'
            ? 'Локальный перевод не сработал — попробуйте онлайн-режим'
            : 'Не удалось связаться с переводчиком';
        _loading = false;
      });
    }
  }

  void _setMode(String mode) {
    if (mode == _mode) return;
    setState(() {
      _mode = mode;
      widget.settings.engineMode = mode;
      _displayOverride = null;
    });
    final text = _controller.text.trim();
    if (text.isNotEmpty) _translate(text);
  }

  void _swapDirection() {
    setState(() {
      _pinnedFrom = _from == 'en' ? 'ru' : 'en';
      _displayOverride = null;
    });
    final text = _controller.text.trim();
    if (text.isNotEmpty) _translate(text);
  }

  /// Правка результата на месте: в поле попадает то, что сейчас показано —
  /// машинный перевод, выбранный словарный вариант или предыдущая правка.
  void _startEdit() {
    setState(() {
      _editController.text = _output;
      _editing = true;
    });
  }

  /// Пустая правка ведёт как отмена: затирать перевод пустотой нельзя.
  void _applyEdit() {
    setState(() {
      _editing = false;
      final text = _editController.text.trim();
      if (text.isNotEmpty) _displayOverride = text;
    });
  }

  void _cancelEdit() {
    setState(() {
      _editing = false;
    });
  }

  /// Пара для сохранения — ровно то, что сейчас показано: текст и
  /// направление берутся из результата, а не из живого поля ввода
  /// (в окне дебаунса они уже могут разойтись).
  (String en, String ru) get _pair {
    final t = _result!;
    return t.from == 'en' ? (t.input, _output) : (_output, t.input);
  }

  bool get _isSaved {
    if (_result == null || _output.isEmpty) return false;
    final p = _pair;
    return widget.store.contains(p.$1, p.$2);
  }

  Future<void> _save() async {
    if (_result == null) return;
    final p = _pair;
    if (p.$1.isEmpty || p.$2.isEmpty) return;
    bool added;
    try {
      added = await widget.store.add(p.$1, p.$2);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Не удалось записать словарь — слово не сохранено'),
          ),
        );
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            added
                ? 'Слово сохранено — оно в разделе «Слова»'
                : 'Это слово уже в словаре',
          ),
        ),
      );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Inks.paper,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 30, 20, 44),
            children: [
              _directionRow(),
              const SizedBox(height: 14),
              NoteBlock(
                padding: const EdgeInsets.fromLTRB(32, 8, 18, 8),
                child: TextField(
                  controller: _controller,
                  minLines: 3,
                  maxLines: 6,
                  cursorColor: Inks.inkBlue,
                  style: Type.bodyLarge,
                  decoration: InputDecoration(
                    hintText: 'Введите слово или фразу…',
                    hintStyle: Type.bodyLarge.copyWith(
                      color: Inks.muted.withValues(alpha: 0.65),
                    ),
                    border: InputBorder.none,
                    isCollapsed: true,
                    suffixIcon: _controller.text.trim().isEmpty
                        ? null
                        : IconButton(
                            onPressed: _controller.clear,
                            tooltip: 'Очистить',
                            icon: const Icon(Icons.close_rounded, size: 18),
                            color: Inks.muted,
                          ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Center(
                  child: Icon(
                    Icons.keyboard_double_arrow_down_rounded,
                    size: 17,
                    color: Inks.muted,
                  ),
                ),
              ),
              _outputBlock(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _directionRow() {
    return Row(
      children: [
        _LangChip(from: _from, to: _to, onTap: _swapDirection),
        const SizedBox(width: 10),
        _EngineToggle(mode: _mode, onChanged: _setMode),
      ],
    );
  }

  Widget _outputBlock() {
    if (_loading) {
      return NoteBlock(
        minHeight: 150,
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 13,
                height: 13,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Inks.inkBlue,
                ),
              ),
              const SizedBox(width: 10),
              Text('Переводим…', style: Type.label),
            ],
          ),
        ),
      );
    }
    if (_error != null) {
      return NoteBlock(
        minHeight: 150,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.cloud_off_rounded,
                    size: 16,
                    color: Inks.penRed,
                  ),
                  const SizedBox(width: 8),
                  Text(_error!, style: Type.body),
                ],
              ),
              TextButton(
                onPressed: () => _translate(
                  _requestedText.isEmpty
                      ? _controller.text.trim()
                      : _requestedText,
                ),
                style: TextButton.styleFrom(textStyle: Type.button),
                child: const Text('Повторить'),
              ),
              if (_mode == 'local')
                TextButton(
                  onPressed: () => _setMode('online'),
                  style: TextButton.styleFrom(textStyle: Type.button),
                  child: const Text('Онлайн-режим'),
                ),
            ],
          ),
        ),
      );
    }
    final t = _result;
    if (t == null) {
      return NoteBlock(
        minHeight: 150,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Здесь появится перевод',
                style: Type.entrySub.copyWith(color: Inks.muted),
              ),
              const SizedBox(height: 6),
              Text(
                'Перевод работает в обе стороны: начните печатать —\nнаправление определится само.',
                style: Type.label,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }
    final outputColor = t.to == 'ru' ? Inks.penRed : Inks.inkBlue;
    final label = t.to == 'ru' ? 'русский' : 'английский';
    if (_editing) {
      // Режим правки: вместо текста результата — поле, вместо «Сохранить» —
      // «Готово» и крестик. Словарные чипы не нужны, пока правят вручную.
      return NoteBlock(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(label, style: Type.label),
                const Spacer(),
                TextButton(
                  onPressed: _applyEdit,
                  style: TextButton.styleFrom(textStyle: Type.button),
                  child: const Text('Готово'),
                ),
                IconButton(
                  onPressed: _cancelEdit,
                  tooltip: 'Отменить правку',
                  icon: const Icon(Icons.close_rounded, size: 18),
                  color: Inks.muted,
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _editController,
              autofocus: true,
              minLines: 2,
              maxLines: 6,
              cursorColor: outputColor,
              style: Type.translation.copyWith(color: outputColor),
              decoration: InputDecoration(
                hintText: 'Свой вариант…',
                hintStyle: Type.translation.copyWith(
                  color: Inks.muted.withValues(alpha: 0.65),
                ),
                border: InputBorder.none,
                isCollapsed: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ],
        ),
      );
    }
    final saved = _isSaved;
    return NoteBlock(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(label, style: Type.label),
              const Spacer(),
              IconButton(
                onPressed: _startEdit,
                tooltip: 'Свой перевод',
                icon: const Icon(Icons.edit_rounded, size: 18),
                color: Inks.muted,
              ),
              FilledButton.icon(
                onPressed: _save,
                icon: Icon(
                  saved ? Icons.bookmark : Icons.bookmark_border_rounded,
                  size: 15,
                ),
                label: Text(saved ? 'Сохранено' : 'Сохранить'),
                style: FilledButton.styleFrom(
                  foregroundColor: saved ? Inks.zachet : Inks.inkBlue,
                  backgroundColor: (saved ? Inks.zachet : Inks.inkBlue)
                      .withValues(alpha: 0.10),
                  textStyle: Type.button.copyWith(fontSize: 13),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  minimumSize: Size.zero,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SelectableText(
            _output,
            style: Type.translation.copyWith(color: outputColor),
          ),
          if (t.dict.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final entry in t.dict.take(3)) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 52,
                    child: Text(
                      TranslatorService.posLabel(entry.pos),
                      style: Type.label.copyWith(color: Inks.muted),
                    ),
                  ),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final term in entry.terms.take(6))
                          _DictChip(
                            term: term,
                            selected: _displayOverride == term,
                            onTap: () =>
                                setState(() => _displayOverride = term),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );
  }
}

class _LangChip extends StatelessWidget {
  const _LangChip({required this.from, required this.to, required this.onTap});

  final String from;
  final String to;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Поменять направление перевода',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _LangSquare(code: from.toUpperCase()),
              const Icon(
                Icons.arrow_right_alt_rounded,
                size: 18,
                color: Inks.muted,
              ),
              _LangSquare(code: to.toUpperCase()),
            ],
          ),
        ),
      ),
    );
  }
}

class _EngineToggle extends StatelessWidget {
  const _EngineToggle({required this.mode, required this.onChanged});

  final String mode;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Inks.hairline),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _segment(
            id: 'local',
            label: 'локально',
            tooltip: 'Нейросеть на устройстве: мгновенно, офлайн, без словарных вариантов',
          ),
          _segment(
            id: 'online',
            label: 'онлайн',
            tooltip: 'Онлайн-переводчик: чуть точнее на сложных фразах, со словарными вариантами',
          ),
        ],
      ),
    );
  }

  Widget _segment({
    required String id,
    required String label,
    required String tooltip,
  }) {
    final selected = mode == id;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: () => onChanged(id),
        borderRadius: BorderRadius.circular(7),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: selected
                ? Inks.inkBlue.withValues(alpha: 0.10)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            label,
            style: Type.chip.copyWith(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? Inks.inkBlue : Inks.muted,
            ),
          ),
        ),
      ),
    );
  }
}

class _LangSquare extends StatelessWidget {
  const _LangSquare({required this.code});

  final String code;

  Color get _color => code == 'EN' ? Inks.inkBlue : Inks.penRed;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: _color,
        borderRadius: BorderRadius.circular(6),
      ),
      alignment: Alignment.center,
      child: Text(
        code,
        style: Type.button.copyWith(fontSize: 10.5, color: Colors.white),
      ),
    );
  }
}

class _DictChip extends StatelessWidget {
  const _DictChip({
    required this.term,
    required this.selected,
    required this.onTap,
  });

  final String term;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? Inks.ruled : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? Inks.inkBlue : Inks.hairline),
        ),
        child: Text(term, style: Type.chip),
      ),
    );
  }
}
