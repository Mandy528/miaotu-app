import 'package:material_ui/material_ui.dart';

import 'app_motion.dart';
import 'app_primary_button.dart';
import 'design_tokens.dart';

/// 打开提醒时间弹层，返回一天内的分钟数（0–1439）；取消返回 null。
/// 取消不改动原时间（SPEC M5 2.2）。
Future<int?> showAppTimePicker(
  BuildContext context, {
  required int initialMinutes,
}) {
  return showModalBottomSheet<int>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (BuildContext context) {
      return _AppTimePickerSheet(initialMinutes: initialMinutes);
    },
  );
}

/// DESIGN.md 6.18 / 6.10 时间弹层：底部弹层 + 时 / 分两列，
/// 列宽 72、行高 48，选中行 17/500 并整行铺 surface-tint 选中带。
class _AppTimePickerSheet extends StatefulWidget {
  const _AppTimePickerSheet({required this.initialMinutes});

  final int initialMinutes;

  @override
  State<_AppTimePickerSheet> createState() => _AppTimePickerSheetState();
}

class _AppTimePickerSheetState extends State<_AppTimePickerSheet> {
  late int _hour = widget.initialMinutes ~/ 60;
  late int _minute = widget.initialMinutes % 60;

  @override
  Widget build(BuildContext context) {
    final double safeBottom = MediaQuery.paddingOf(context).bottom;

    return Container(
      padding: EdgeInsets.only(bottom: safeBottom),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
      ),
      decoration: const BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheetTop),
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(height: 8),
            Container(
              width: 32,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.divider,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            const Text('提醒时间', style: AppTextStyles.navEmphasis),
            const SizedBox(height: 12),
            SizedBox(
              height: 160,
              child: Stack(
                children: <Widget>[
                  Positioned(
                    left: AppSpacing.page,
                    right: AppSpacing.page,
                    top: 56,
                    height: 48,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.surfaceTint,
                        borderRadius: BorderRadius.circular(AppRadius.control),
                      ),
                    ),
                  ),
                  Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _TimeColumn(
                          wheelKey: const ValueKey<String>(
                            'time-picker-hour-wheel',
                          ),
                          keyPrefix: 'time-picker-hour',
                          count: 24,
                          initialIndex: widget.initialMinutes ~/ 60,
                          onChanged: (int value) =>
                              setState(() => _hour = value),
                        ),
                        const SizedBox(width: 24),
                        _TimeColumn(
                          wheelKey: const ValueKey<String>(
                            'time-picker-minute-wheel',
                          ),
                          keyPrefix: 'time-picker-minute',
                          count: 60,
                          initialIndex: widget.initialMinutes % 60,
                          onChanged: (int value) =>
                              setState(() => _minute = value),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
              child: AppPrimaryButton(
                key: const ValueKey<String>('time-picker-confirm'),
                label: '确定',
                expand: true,
                onPressed: () =>
                    Navigator.of(context).pop(_hour * 60 + _minute),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

/// 单列滚动：行高 48，中间一行为选中行；滚动停在整数行，点行也可直接选中。
class _TimeColumn extends StatefulWidget {
  const _TimeColumn({
    required this.wheelKey,
    required this.keyPrefix,
    required this.count,
    required this.initialIndex,
    required this.onChanged,
  });

  final Key wheelKey;
  final String keyPrefix;
  final int count;
  final int initialIndex;
  final ValueChanged<int> onChanged;

  @override
  State<_TimeColumn> createState() => _TimeColumnState();
}

class _TimeColumnState extends State<_TimeColumn> {
  static const double _rowHeight = 48;
  static const double _verticalPadding = 56;

  late final ScrollController _controller = ScrollController(
    initialScrollOffset: widget.initialIndex * _rowHeight,
  );
  late int _index = widget.initialIndex;
  bool _settling = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification is ScrollEndNotification && !_settling) {
      _snap();
    }
    return false;
  }

  Future<void> _snap() async {
    if (!mounted || !_controller.hasClients) {
      return;
    }
    final double offset = _controller.offset;
    final int index = (offset / _rowHeight).round().clamp(0, widget.count - 1);
    final double target = index * _rowHeight;
    if ((offset - target).abs() > 0.5) {
      await _moveTo(target);
    }
    _select(index);
  }

  /// 滚动到整数行：系统减少动态效果时直接跳，不做动画。
  Future<void> _moveTo(double target) async {
    if (!_controller.hasClients) {
      return;
    }
    _settling = true;
    if (AppMotion.reduce(context)) {
      _controller.jumpTo(target);
      _settling = false;
      return;
    }
    await _controller.animateTo(
      target,
      duration: AppMotion.reducedFade,
      curve: AppMotion.enterCurve,
    );
    _settling = false;
  }

  Future<void> _select(int index) async {
    if (_index != index) {
      setState(() => _index = index);
      widget.onChanged(index);
    }
  }

  Future<void> _tapRow(int index) async {
    if (!mounted || !_controller.hasClients) {
      return;
    }
    await _moveTo(index * _rowHeight);
    await _select(index);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 72,
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: ListView.builder(
          key: widget.wheelKey,
          controller: _controller,
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.symmetric(vertical: _verticalPadding),
          itemExtent: _rowHeight,
          itemCount: widget.count,
          itemBuilder: (BuildContext context, int index) {
            final bool selected = index == _index;
            return Semantics(
              button: true,
              selected: selected,
              child: GestureDetector(
                key: ValueKey<String>('${widget.keyPrefix}-$index'),
                behavior: HitTestBehavior.opaque,
                onTap: () => _tapRow(index),
                child: Center(
                  child: Text(
                    index.toString().padLeft(2, '0'),
                    style: selected
                        ? AppTextStyles.navEmphasis
                        : AppTextStyles.body.copyWith(
                            color: AppColors.textTertiary,
                          ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
