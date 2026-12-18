import 'package:material_ui/material_ui.dart';

import '../../../core/ui/app_top_nav.dart';

/// 答疑占位页（M1 只显示标题，不含业务元素）。
class QaPage extends StatelessWidget {
  const QaPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          AppTopNav(title: '答疑'),
          Expanded(child: SizedBox.shrink()),
        ],
      ),
    );
  }
}
