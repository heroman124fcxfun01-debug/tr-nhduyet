import 'package:flutter/material.dart';

import '../../core/widgets/glass.dart';

/// Mục Music để trống theo yêu cầu, sẽ làm sau.
class MusicScreen extends StatelessWidget {
  const MusicScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Stack(
      fit: StackFit.expand,
      children: [GlassBackdrop(), SafeArea(child: SizedBox.expand())],
    );
  }
}
