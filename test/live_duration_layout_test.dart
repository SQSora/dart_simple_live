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
}
