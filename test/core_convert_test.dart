import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_core/simple_live_core.dart';

void main() {
  test('asBool accepts bool, numbers and common string values', () {
    expect(asBool(true), isTrue);
    expect(asBool(false), isFalse);
    expect(asBool(1), isTrue);
    expect(asBool(0), isFalse);
    expect(asBool("1"), isTrue);
    expect(asBool("0"), isFalse);
    expect(asBool("true"), isTrue);
    expect(asBool("FALSE"), isFalse);
    expect(asBool("on"), isTrue);
    expect(asBool("off"), isFalse);
    expect(asBool(null), isFalse);
    expect(asBool("unknown", fallback: true), isTrue);
  });
}
