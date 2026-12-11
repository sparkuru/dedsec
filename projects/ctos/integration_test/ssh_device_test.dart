import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:ctos/main.dart' as app;

/// On-device smoke test: the real app, the real native libraries and the board.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('launches the overview and reaches the terminal tab', (tester) async {
    app.main();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('概览'), findsWidgets);
    await tester.tap(find.textContaining('终端').first);
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('终端'), findsWidgets);
  });
}
