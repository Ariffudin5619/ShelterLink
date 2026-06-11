import 'package:flutter/material.dart';

class AppSnackbar {
  AppSnackbar._();

  static const double _borderRadius = 16.0;
  static const Duration _defaultDuration = Duration(seconds: 4);

  static void _show(
    BuildContext context,
    String message, {
    Duration? duration,
    IconData? leadingIcon,
    Color? backgroundColor,
    Color? textColor,
  }) {
    final media = MediaQuery.of(context);
    final maxWidth = media.size.width > 700 ? 640.0 : media.size.width - 32.0;
    final bg = backgroundColor ?? Colors.grey.shade900;
    final txt = textColor ?? Colors.white;

    final snack = SnackBar(
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      duration: duration ?? _defaultDuration,
      backgroundColor: Colors.transparent,
      margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
      content: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(_borderRadius),
            boxShadow: [
              BoxShadow(
                color: Color.fromRGBO(0, 0, 0, 0.08),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (leadingIcon != null) ...[
                  Icon(leadingIcon, color: txt, size: 20),
                  const SizedBox(width: 12),
                ],
                Flexible(
                  child: Text(
                    message,
                    style: TextStyle(color: txt, fontSize: 14, height: 1.3),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    ScaffoldMessenger.of(context).showSnackBar(snack);
  }

  static void showSuccess(BuildContext context, String message, {Duration? duration, IconData? icon}) {
    _show(
      context,
      message,
      duration: duration,
      leadingIcon: icon ?? Icons.check_circle,
      backgroundColor: Colors.green[600],
      textColor: Colors.white,
    );
  }

  static void showError(BuildContext context, String message, {Duration? duration, IconData? icon}) {
    _show(
      context,
      message,
      duration: duration,
      leadingIcon: icon ?? Icons.error,
      backgroundColor: Colors.red[600],
      textColor: Colors.white,
    );
  }

  static void showInfo(BuildContext context, String message, {Duration? duration, IconData? icon}) {
    _show(
      context,
      message,
      duration: duration,
      leadingIcon: icon ?? Icons.info,
      backgroundColor: Colors.blue[600],
      textColor: Colors.white,
    );
  }

  static void showWarning(BuildContext context, String message, {Duration? duration, IconData? icon}) {
    _show(
      context,
      message,
      duration: duration,
      leadingIcon: icon ?? Icons.warning,
      backgroundColor: Colors.amber[800],
      textColor: Colors.white,
    );
  }
}
