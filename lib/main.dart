import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'game/prefs.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await AppPrefs.load();
  runApp(ImpostorApp(prefs: prefs));
}
