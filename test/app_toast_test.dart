import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/widgets/toast/app_toast.dart';

void main() {
  tearDown(AppToast.dismiss);

  Widget buildHost() {
    return MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => AppToast.show(context, "已复制"),
              child: const Text("show"),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('shows and dismisses a toast', (tester) async {
    await tester.pumpWidget(buildHost());

    await tester.tap(find.text("show"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text("已复制"), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text("已复制"), findsNothing);
  });

  testWidgets('replaces the previous toast', (tester) async {
    await tester.pumpWidget(buildHost());
    final context = tester.element(find.text("show"));

    AppToast.show(context, "first");
    await tester.pump();
    AppToast.show(context, "second");
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text("first"), findsNothing);
    expect(find.text("second"), findsOneWidget);
  });
}
