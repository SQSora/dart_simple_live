import 'package:flutter/foundation.dart';

class Log {
  static void d(String message) => debugPrint("[D] $message");

  static void i(String message) => debugPrint("[I] $message");

  static void w(String message) => debugPrint("[W] $message");

  static void e(String message, [StackTrace? stackTrace]) {
    debugPrint("[E] $message");
    if (stackTrace != null) {
      debugPrint(stackTrace.toString());
    }
  }

  static void logPrint(Object? message) =>
      debugPrint(message?.toString() ?? "");
}
