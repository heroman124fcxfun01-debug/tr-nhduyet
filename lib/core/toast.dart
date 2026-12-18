import 'package:flutter/material.dart';

/// Thông báo ngắn ở cuối màn hình.
void showToast(BuildContext context, Object message) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text('$message'),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 3),
    ));
}
