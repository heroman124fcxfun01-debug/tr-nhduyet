import 'package:flutter/widgets.dart';

/// Một biểu tượng hai lớp: [primary] là nét, [secondary] là mảng nền mờ.
@immutable
class PhosphorDuotoneIconData {
  const PhosphorDuotoneIconData(this.primary, this.secondary);

  final IconData primary;
  final IconData secondary;

  @override
  bool operator ==(Object other) =>
      other is PhosphorDuotoneIconData && other.primary == primary && other.secondary == secondary;

  @override
  int get hashCode => Object.hash(primary, secondary);
}
