import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Блок-«лист тетради»: белый лист с линовкой и красным полем слева.
/// Универсальный контейнер всех блоков приложения.
class NoteBlock extends StatelessWidget {
  const NoteBlock({
    super.key,
    required this.child,
    this.padding,
    this.minHeight,
    this.width,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double? minHeight;
  final double? width;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    Widget block = Container(
      width: width,
      constraints: minHeight == null
          ? null
          : BoxConstraints(minHeight: minHeight!),
      decoration: BoxDecoration(
        color: Inks.block,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Inks.hairline),
      ),
      child: CustomPaint(
        painter: _RuledPainter(),
        child: Padding(
          padding: padding ?? const EdgeInsets.fromLTRB(32, 14, 18, 14),
          child: child,
        ),
      ),
    );
    if (onTap != null) {
      block = GestureDetector(onTap: onTap, child: block);
    }
    return block;
  }
}

class _RuledPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = Inks.ruled
      ..strokeWidth = 1;
    for (double y = 26; y < size.height; y += 26) {
      canvas.drawLine(Offset(16, y), Offset(size.width - 12, y), line);
    }
    final margin = Paint()
      ..color = Inks.margin
      ..strokeWidth = 1.4;
    canvas.drawLine(const Offset(16, 0), Offset(16, size.height), margin);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
