import 'package:material_ui/material_ui.dart';

import 'bootstrap.dart';
import 'ui/app.dart';

Future<void> main() async => runApp(SkiApp(services: await createServices()));
