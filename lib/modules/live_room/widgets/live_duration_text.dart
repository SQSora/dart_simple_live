import 'package:flutter/material.dart';

final RegExp _digitPattern = RegExp(r'\d');

/// 计算直播时长文本的占位宽度（向上取整，避免亚像素截断）。
///
/// 会同时测量完整文案本身以及将所有数字替换为 `0`–`9` 后的完整模板，
/// 取最大值并向上取整：既保证相同位数下数字变化不引发宽度抖动，
/// 又在数学上保证返回值永远不小于 [value] 的实际测量宽度。
double liveDurationSlotWidth({
  required String value,
  required double Function(String text) measure,
}) {
  final actualWidth = measure(value);
  if (!value.contains(_digitPattern)) {
    return actualWidth.ceilToDouble();
  }
  var maxWidth = actualWidth;
  for (var code = 0x30; code <= 0x39; code++) {
    final digit = String.fromCharCode(code);
    final candidateWidth = measure(value.replaceAll(_digitPattern, digit));
    if (candidateWidth > maxWidth) {
      maxWidth = candidateWidth;
    }
  }
  return maxWidth.ceilToDouble();
}

/// 按与 [Text.build] 一致的规则解析实际参与排版的 [TextStyle]。
///
/// 仅用于 [TextPainter] 测量宽度，避免将合并后的 [TextStyle] 重复传给 [Text]
/// 导致 `MediaQuery` 的行高/字距覆写被二次叠加。
TextStyle resolveLiveDurationTextStyle(BuildContext context, TextStyle style) {
  final defaultTextStyle = DefaultTextStyle.of(context);
  var effectiveTextStyle = style.inherit
      ? defaultTextStyle.style.merge(style)
      : style;
  if (MediaQuery.boldTextOf(context)) {
    effectiveTextStyle = effectiveTextStyle.merge(
      const TextStyle(fontWeight: FontWeight.bold),
    );
  }
  final lineHeightScaleFactor = MediaQuery.maybeLineHeightScaleFactorOverrideOf(
    context,
  );
  final letterSpacing = MediaQuery.maybeLetterSpacingOverrideOf(context);
  final wordSpacing = MediaQuery.maybeWordSpacingOverrideOf(context);
  if (lineHeightScaleFactor != null ||
      letterSpacing != null ||
      wordSpacing != null) {
    effectiveTextStyle = effectiveTextStyle.merge(
      TextStyle(
        height: lineHeightScaleFactor,
        letterSpacing: letterSpacing,
        wordSpacing: wordSpacing,
      ),
    );
  }
  return effectiveTextStyle;
}

/// 直播间底栏开播时长文本。
///
/// 使用与 [Text] 完全对齐的样式与上下文度量结果作为 `minWidth`，
/// 不设置固定窄宽或固定高度，从结构上杜绝水平与垂直裁切，
/// 同时保持同位数数字切换时不发生抖动。
class LiveDurationText extends StatelessWidget {
  const LiveDurationText({
    required this.value,
    this.style = defaultStyle,
    super.key,
  });

  static const TextStyle defaultStyle = TextStyle(
    color: Colors.white,
    fontSize: 16,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  final String value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final resolvedStyle = resolveLiveDurationTextStyle(context, style);
    final textScaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    final textHeightBehavior = DefaultTextHeightBehavior.maybeOf(context);

    final minWidth = liveDurationSlotWidth(
      value: value,
      measure: (text) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: resolvedStyle),
          textDirection: direction,
          textScaler: textScaler,
          locale: locale,
          textHeightBehavior: textHeightBehavior,
          maxLines: 1,
        )..layout();
        final width = painter.width;
        painter.dispose();
        return width;
      },
    );

    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: minWidth),
      child: Text(
        value,
        maxLines: 1,
        softWrap: false,
        textAlign: TextAlign.start,
        style: style,
      ),
    );
  }
}
