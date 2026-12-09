import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'services/app_database.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final database = await AppDatabase.open();
  runApp(PixelGridApp(database: database));
}
