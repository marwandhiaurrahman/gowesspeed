import 'package:material_ui/material_ui.dart';

import 'ui/core/theme/app_theme.dart';
import 'ui/features/shell/views/main_shell.dart';

void main() {
  runApp(const GowesSpeedApp());
}

class GowesSpeedApp extends StatelessWidget {
  const GowesSpeedApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GowesSpeed',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const MainShell(),
    );
  }
}
