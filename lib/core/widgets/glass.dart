import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../theme/neo_shapes.dart';
import 'liquid_glass.dart';

/// Khối kính mờ đục, mặt nhám: không nhìn xuyên và không làm nhòe nền (làm nhòe là phép vẽ nặng
/// nhất, gây giật khi đang phát video / nhạc). Viền sáng và bóng đổ giữ cảm giác khối kính.
class GlassBox extends StatelessWidget {
  const GlassBox({
    super.key,
    required this.child,
    this.radius = 99,
    this.padding,
    this.height,
    this.width,
    this.blur = 22,
    this.tint,
    this.shrink = false,
    this.liquid = true,
    this.density,
  });

  /// Độ đục của mặt kính ở mức cài đặt mặc định (bỏ trống = theo loại kính). Menu cần đục hơn để đọc rõ.
  final double? density;

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final double? height;
  final double? width;

  /// Không còn làm nhòe nền; chỉ còn dùng để chọn bóng đổ đậm / nhạt ở kiểu kính cũ.
  final double blur;

  /// Màu nhấn nhẹ phủ lên kính (ví dụ ô đang chọn).
  final Color? tint;

  /// true = ôm vừa nội dung (không căn giữa nên không phình ra hết chỗ trống), dùng cho menu xổ.
  final bool shrink;

  /// true = kính lỏng kiểu iPhone (iOS 26): làm mờ kèm tăng độ đậm màu nền, mép sáng bắt ánh
  /// theo hướng, bóng chỉ đổ ra phía ngoài. false = kiểu kính cũ của app.
  final bool liquid;

  /// Màu mặt kính một lớp theo đúng độ trong suốt đã chỉnh trong Cài đặt.
  /// Mọi thẻ, nút, hộp thoại, bảng dùng chung màu này để cả app đồng nhất.
  static Color fill(bool dark) => frost(dark, 0.80);

  /// Kính đục: [mid] là độ đục mong muốn, không bao giờ dưới 0.9 vì phía sau không được làm nhòe.
  /// Thanh trong Cài đặt chỉ chỉnh được trong khoảng đục.
  static Color frost(bool dark, double mid) {
    final v = AppSettings.instance.glassOpacity;
    final a = (0.9 + 0.1 * v + (mid - 0.8) * 0.2).clamp(0.9, 1.0).toDouble();
    return (dark ? const Color(0xFF2A2A31) : const Color(0xFFEDEDF1)).withValues(alpha: a);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final r = BorderRadius.circular(radius);
    if (liquid) {
      return CustomPaint(
        painter: _GlassShadowPainter(radius, dark),
        child: ClipRRect(
          borderRadius: r,
          child: _body(dark, r),
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: [
          // Bóng sát mép cho cảm giác khối kính dày, rồi bóng rộng mềm phía dưới.
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.35 : 0.10),
            blurRadius: 4,
            offset: const Offset(0, 1.5),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.30 : (blur > 0 ? 0.16 : 0.09)),
            blurRadius: blur > 0 ? 24 : 12,
            offset: Offset(0, blur > 0 ? 9 : 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: r,
        child: _body(dark, r),
      ),
    );
  }

  Widget _body(bool dark, BorderRadius r) {
    // Độ đục chỉnh trong cài đặt: 0.5 là mức mặc định; có thể pha màu kính.
    final st = AppSettings.instance;
    final mix = st.glassTint == 0 ? null : Color(st.glassTint);
    // Pha màu kiểu nhỏ mực vào nước: kính vẫn trong như cũ, màu chỉ loang nhẹ thành mảng và sóng.
    final mid = density ?? (liquid ? 0.76 : 0.80);
    // Mép trên sáng hơn một chút cho ra khối kính.
    final face = frost(dark, mid);
    final shown = [Color.lerp(face, Colors.white.withValues(alpha: face.a), dark ? 0.05 : 0.35)!, face];
    final t = tint;
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        borderRadius: r,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: t == null
              ? shown
              : [
                  // Màu nhấn pha trên nền đục, không để lộ phía sau.
                  Color.alphaBlend(t.withValues(alpha: 0.50), face),
                  Color.alphaBlend(t.withValues(alpha: 0.22), face),
                ],
        ),
      ),
      child: CustomPaint(
        painter: _GrainPainter(),
        child: CustomPaint(
        painter: mix == null || t != null
            ? null
            : _InkPainter(mix, dark ? 1.25 : 1.0, st.glassOpacity),
        child: CustomPaint(
          // Vệt sáng cong ở nửa trên nằm dưới nội dung; viền sáng bóng nằm trên cùng.
          painter: liquid ? _LiquidGlossPainter(radius, dark) : _LiquidSheenPainter(radius, dark),
          foregroundPainter:
              liquid ? _GlassEdgePainter(radius, dark) : _LiquidRimPainter(radius, dark),
          child: Container(
            padding: padding,
            alignment: shrink ? null : Alignment.center,
            child: child,
          ),
        ),
      ),
      ),
    );
  }
}

class _GrainPainter extends CustomPainter {
  _GrainPainter() : super(repaint: Grain.image) {
    Grain.load();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    Grain.paint(canvas, RRect.fromRectAndRadius(Offset.zero & size, Radius.zero));
  }

  @override
  bool shouldRepaint(_GrainPainter o) => false;
}
