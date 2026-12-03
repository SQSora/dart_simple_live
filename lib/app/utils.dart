import 'package:flutter/material.dart';

class Utils {
  static String onlineToString(int num) {
    if (num >= 10000) {
      return "${(num / 10000.0).toStringAsFixed(1)}万";
    }
    return num.toString();
  }

  /// 根据开播时间戳生成「1小时23分钟」形式的时长文案。
  static String liveDuration(String? startTime) {
    final start = int.tryParse(startTime ?? "");
    if (start == null || start <= 0) {
      return "";
    }
    final seconds =
        DateTime.now().millisecondsSinceEpoch ~/ 1000 - start;
    if (seconds < 0) {
      return "";
    }
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    if (hours == 0 && minutes == 0) {
      return "刚刚";
    }
    final hourText = hours > 0 ? "$hours小时" : "";
    final minuteText = minutes > 0 ? "$minutes分钟" : "";
    return "$hourText$minuteText";
  }

  static String parseTime(DateTime? dt) {
    if (dt == null) {
      return "";
    }

    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return "${_two(dt.hour)}:${_two(dt.minute)}";
    }
    if (dt.year == now.year) {
      return "${_two(dt.month)}-${_two(dt.day)} ${_two(dt.hour)}:${_two(dt.minute)}";
    }
    return "${dt.year}-${_two(dt.month)}-${_two(dt.day)} ${_two(dt.hour)}:${_two(dt.minute)}";
  }

  static Future<bool> showConfirmDialog(
    BuildContext context,
    String content, {
    String title = "提示",
    String confirm = "确定",
    String cancel = "取消",
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(title),
          content: Text(content),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(confirm),
            ),
          ],
        );
      },
    );
    return result ?? false;
  }

  static String _two(int value) => value.toString().padLeft(2, "0");
}
