import 'package:material_ui/material_ui.dart';

import 'app/app_dependencies.dart';
import 'app/miaotu_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final AppDependencies dependencies = await AppDependencies.production();
  runApp(MiaotuApp(dependencies: dependencies));
}
