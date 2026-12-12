// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

class AxichatAppIconAvatar extends StatelessWidget {
  const AxichatAppIconAvatar({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final shape = SquircleBorder(
      cornerRadius: axiAvatarSquircleRadius(context, size),
    );
    return SizedBox.square(
      dimension: size,
      child: ClipPath(
        clipBehavior: Clip.antiAlias,
        clipper: ShapeBorderClipper(shape: shape),
        child: CustomPaint(
          painter: const _AxichatAppIconPainter(),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _AxichatAppIconPainter extends CustomPainter {
  const _AxichatAppIconPainter();

  // BEGIN GENERATED AXICHAT MARK
  static const double _sourceExtent = 1024.0;
  static Path get _markPath => Path()
    ..moveTo(138.66071428571428, 295.14285714285717)
    ..lineTo(512.0, 488.95892857142854)
    ..lineTo(885.3392857142857, 295.14285714285717)
    ..lineTo(512.0, 631.5178571428571)
    ..close()
    ..moveTo(286.38924860371, 530.408097397916)
    ..lineTo(353.790581756664, 591.136031228796)
    ..lineTo(121.410714285714, 728.857142857143)
    ..close()
    ..moveTo(737.61075139629, 530.408097397916)
    ..lineTo(670.209418243336, 591.136031228796)
    ..lineTo(902.589285714286, 728.857142857143)
    ..close();
  // END GENERATED AXICHAT MARK

  @override
  void paint(Canvas canvas, Size size) {
    final backgroundPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = Colors.black;
    canvas.drawRect(Offset.zero & size, backgroundPaint);

    final markPaint = Paint()
      ..style = PaintingStyle.fill
      ..isAntiAlias = true
      ..color = Colors.white;

    canvas
      ..save()
      ..scale(size.width / _sourceExtent, size.height / _sourceExtent)
      ..drawPath(_markPath, markPaint)
      ..restore();
  }

  @override
  bool shouldRepaint(covariant _AxichatAppIconPainter oldDelegate) => false;
}
