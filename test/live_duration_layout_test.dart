import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/modules/live_room/widgets/live_video_area.dart';

void main() {
  double proportionalMeasure(String text) {
    var width = 0.0;
    for (final rune in text.runes) {
      final char = String.fromCharCode(rune);
      width += switch (char) {
        '0' => 10,
        '1' => 4,
        '2' => 8,
        '3' => 8,
        '4' => 9,
        '5' => 8,
        '6' => 8,
        '7' => 7,
        '8' => 10,
        '9' => 8,
        ':' => 3,
        _ => 12,
      };
    }
    return width;
  }

  test('live duration slot width is stable for proportional digits', () {
    final first = liveDurationSlotWidth(
      value: "00:01:10",
      measure: proportionalMeasure,
    );
    final second = liveDurationSlotWidth(
      value: "00:01:11",
      measure: proportionalMeasure,
    );

    expect(first, second);
    expect(
      liveDurationSlotWidth(value: "1:10", measure: proportionalMeasure),
      liveDurationSlotWidth(value: "1:11", measure: proportionalMeasure),
    );
    expect(first, greaterThan(0));
  });

  test('live duration slot width grows when digit count increases', () {
    final short = liveDurationSlotWidth(
      value: "99:59:59",
      measure: proportionalMeasure,
    );
    final long = liveDurationSlotWidth(
      value: "100:00:00",
      measure: proportionalMeasure,
    );

    expect(long, greaterThan(short));
  });

  test('non numeric duration uses its measured width', () {
    expect(
      liveDurationSlotWidth(value: "直播中", measure: proportionalMeasure),
      36,
    );
  });

  test('rounds fractional widths up to avoid subpixel clipping', () {
    expect(liveDurationSlotWidth(value: "直播中", measure: (_) => 48.2), 49.0);
    expect(
      liveDurationSlotWidth(value: "00:00:00", measure: (_) => 71.01),
      72.0,
    );
  });

  test('never returns less than the measured width of the actual value', () {
    double kerningMeasure(String text) {
      if (text == '12:34:56') {
        return 95.3;
      }
      return 80.0;
    }

    expect(
      liveDurationSlotWidth(value: '12:34:56', measure: kerningMeasure),
      96.0,
    );
  });

  test('evaluates full templates when context alters widest digit', () {
    double contextMeasure(String text) {
      // 模拟单字 '8' 更宽，但完整串里 '7' 与 ':' 组合因字距更宽。
      if (text == '8') {
        return 12;
      }
      if (text == '7') {
        return 9;
      }
      if (text.contains('77:77:77')) {
        return 104.4;
      }
      if (text.contains('88:88:88')) {
        return 96.0;
      }
      return 80.0;
    }

    expect(
      liveDurationSlotWidth(value: '12:34:56', measure: contextMeasure),
      105.0,
    );
  });

  group('LiveDurationText widget', () {
    const samples = [
      '00:00:00',
      '00:00:09',
      '00:00:10',
      '11:11:11',
      '88:88:88',
      '99:59:59',
      '100:00:00',
      '直播中',
      '轮播',
    ];

    Future<void> pumpDuration(
      WidgetTester tester, {
      required String value,
      required double letterSpacing,
      required bool boldText,
      required double textScale,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(useMaterial3: true),
          locale: const Locale('zh', 'CN'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('zh', 'CN')],
          home: Scaffold(
            backgroundColor: Colors.black,
            body: Center(
              child: MediaQuery(
                data: MediaQueryData(
                  boldText: boldText,
                  textScaler: TextScaler.linear(textScale),
                ),
                child: DefaultTextStyle(
                  style: ThemeData(useMaterial3: true).textTheme.bodyMedium!
                      .copyWith(letterSpacing: letterSpacing),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LiveDurationText(value: value),
                      const SizedBox(width: 6),
                      const SizedBox(
                        key: Key('duration_neighbor'),
                        width: 20,
                        height: 20,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    for (final config in [
      (
        name: 'M3 default letterSpacing 0.25',
        spacing: 0.25,
        bold: false,
        scale: 1.0,
      ),
      (
        name: 'large letterSpacing 3.0 + bold + 1.2x',
        spacing: 3.0,
        bold: true,
        scale: 1.2,
      ),
    ]) {
      testWidgets('never clips horizontally or vertically (${config.name})', (
        tester,
      ) async {
        for (final sample in samples) {
          await pumpDuration(
            tester,
            value: sample,
            letterSpacing: config.spacing,
            boldText: config.bold,
            textScale: config.scale,
          );

          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.byType(LiveDurationText),
              matching: find.byType(RichText),
            ),
          );
          expect(
            paragraph.didExceedMaxLines,
            isFalse,
            reason: '$sample (${config.name}) 不应超过单行或发生截断',
          );
          expect(
            paragraph.size.width,
            greaterThanOrEqualTo(
              paragraph.getMaxIntrinsicWidth(double.infinity) - 0.01,
            ),
            reason: '$sample (${config.name}) 渲染宽度小于固有宽度',
          );
          expect(
            paragraph.size.height,
            greaterThanOrEqualTo(
              paragraph.getMaxIntrinsicHeight(double.infinity) - 0.01,
            ),
            reason: '$sample (${config.name}) 渲染高度小于固有高度',
          );
          expect(tester.takeException(), isNull);
        }
      });
    }

    testWidgets(
      'keeps neighbor position stable for same digit count and grows cleanly',
      (tester) async {
        await pumpDuration(
          tester,
          value: '00:00:09',
          letterSpacing: 0.25,
          boldText: true,
          textScale: 1.2,
        );
        final baseWidth = tester.getSize(find.byType(LiveDurationText)).width;
        final baseNeighborLeft = tester
            .getRect(find.byKey(const Key('duration_neighbor')))
            .left;

        for (final sample in ['11:11:11', '88:88:88', '99:59:59']) {
          await pumpDuration(
            tester,
            value: sample,
            letterSpacing: 0.25,
            boldText: true,
            textScale: 1.2,
          );
          expect(
            tester.getSize(find.byType(LiveDurationText)).width,
            closeTo(baseWidth, 0.01),
            reason: '$sample 下时长槽位宽度应保持稳定',
          );
          expect(
            tester.getRect(find.byKey(const Key('duration_neighbor'))).left,
            closeTo(baseNeighborLeft, 0.01),
            reason: '$sample 下右侧控件不应位移',
          );
        }

        await pumpDuration(
          tester,
          value: '100:00:00',
          letterSpacing: 0.25,
          boldText: true,
          textScale: 1.2,
        );
        expect(
          tester.getSize(find.byType(LiveDurationText)).width,
          greaterThan(baseWidth),
        );
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: find.byType(LiveDurationText),
            matching: find.byType(RichText),
          ),
        );
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(
          paragraph.size.width,
          greaterThanOrEqualTo(
            paragraph.getMaxIntrinsicWidth(double.infinity) - 0.01,
          ),
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
