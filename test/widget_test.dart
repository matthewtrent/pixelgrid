import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pixelgrid/app.dart';

void main() {
  testWidgets('launches on Home with Resume disabled', (tester) async {
    await tester.pumpWidget(const PixelGridApp());

    expect(find.text('PixelGrid'), findsOneWidget);
    expect(find.text('Play'), findsOneWidget);
    final resume = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Resume'),
    );
    expect(resume.onPressed, isNull);
  });

  for (final entry in {
    'Stats': 'Stats coming soon',
    'Settings': 'Settings coming soon',
    'How to Play': 'How to play coming soon',
  }.entries) {
    testWidgets('${entry.key} opens and X returns to Home', (tester) async {
      await tester.pumpWidget(const PixelGridApp());

      await tester.tap(find.text(entry.key));
      await tester.pumpAndSettle();
      expect(find.text(entry.value), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.text('PixelGrid'), findsOneWidget);
    });
  }

  testWidgets('Play opens Puzzle Select and a puzzle; Home returns', (
    tester,
  ) async {
    await tester.pumpWidget(const PixelGridApp());

    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    expect(find.text('Puzzle Select'), findsOneWidget);
    expect(find.text('5x5'), findsOneWidget);
    expect(find.text('10x10'), findsOneWidget);
    expect(find.text('15x15'), findsOneWidget);

    await tester.tap(find.text('Sample 5x5'));
    await tester.pumpAndSettle();
    expect(find.text('Grid coming soon'), findsOneWidget);

    // Bottom bar: Settings opens, X returns to the puzzle.
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('Grid coming soon'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.home));
    await tester.pumpAndSettle();
    expect(find.text('PixelGrid'), findsOneWidget);
  });
}
