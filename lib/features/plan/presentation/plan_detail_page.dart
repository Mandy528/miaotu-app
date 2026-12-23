import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_action_bar.dart';
import '../../../core/ui/app_date_picker_sheet.dart';
import '../../../core/ui/app_primary_button.dart';
import '../../../core/ui/app_text_field.dart';
import '../../../core/ui/app_toast.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../../../core/utils/date_format.dart';
import '../application/plan_controller.dart';
import '../domain/checkin_status.dart';
import '../domain/plan_adjust.dart';
import '../domain/plan_models.dart';

/// P-11 计划详情（SPEC M7 2.2）：顶部概览与状态行 → 阶段卡片
/// → 右上「更多」（按进度重排 / 重新生成）→ 底部固定「添加任务」。
/// SPEC M10 2.2：任务点击弹层取消，改为长按浮出操作条（改日期 / 编辑 / 删除）。
class PlanDetailPage extends ConsumerStatefulWidget {
  const PlanDetailPage({super.key});

  @override
  ConsumerState<PlanDetailPage> createState() => _PlanDetailPageState();
}

class _PlanDetailPageState extends ConsumerState<PlanDetailPage> {
  PlanTaskEntry? _selected;

  void _select(PlanTaskEntry task) {
    setState(() => _selected = task);
  }

  void _clearSelection() {
    if (_selected != null) {
      setState(() => _selected = null);
    }
  }

  Future<void> _rescheduleSelected() async {
    final PlanTaskEntry? task = _selected;
    if (task == null) {
      return;
    }
    setState(() => _selected = null);
    await _rescheduleTask(context, ref, task);
  }

  Future<void> _editSelected() async {
    final PlanTaskEntry? task = _selected;
    if (task == null) {
      return;
    }
    setState(() => _selected = null);
    await _editTask(context, ref, task);
  }

  Future<void> _deleteSelected() async {
    final PlanTaskEntry? task = _selected;
    if (task == null) {
      return;
    }
    setState(() => _selected = null);
    await _deleteTask(context, ref, task);
  }

  @override
  Widget build(BuildContext context) {
    final PlanState state = ref.watch(planControllerProvider);
    final ActivePlan? plan = state.plan;
    final List<PlanPhaseGroup> phases =
        plan?.phaseGroups() ?? <PlanPhaseGroup>[];
    final List<String> notices = _noticesOf(state);

    return Scaffold(
      backgroundColor: AppColors.bgGroup,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: <Widget>[
            Column(
              children: <Widget>[
                AppTopNav(
                  title: '计划详情',
                  onBack: () =>
                      context.canPop() ? context.pop() : context.go('/plan'),
                  trailing: _MoreButton(
                    onTap: () => _openPlanMoreSheet(context, ref),
                  ),
                ),
                Expanded(
                  child: plan == null
                      ? const SizedBox.shrink()
                      : NotificationListener<ScrollStartNotification>(
                          onNotification:
                              (ScrollStartNotification notification) {
                                _clearSelection();
                                return false;
                              },
                          child: ListView(
                            padding: const EdgeInsets.all(AppSpacing.page),
                            children: <Widget>[
                              Text(
                                plan.examContent,
                                style: AppTextStyles.cardTitle,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${AppDate.monthDay(plan.ddl)} 截止 · '
                                '${plan.totalCount} 项任务',
                                style: AppTextStyles.auxiliary,
                              ),
                              for (final String notice in notices) ...<Widget>[
                                const SizedBox(height: 4),
                                Text(
                                  notice,
                                  key: ValueKey<String>('plan-status-$notice'),
                                  style: AppTextStyles.auxiliaryTertiary,
                                ),
                              ],
                              const SizedBox(height: AppSpacing.page),
                              for (
                                int index = 0;
                                index < phases.length;
                                index++
                              ) ...<Widget>[
                                _DetailPhaseCard(
                                  group: phases[index],
                                  phaseNumber: index + 1,
                                  selectedId: _selected?.id,
                                  onTaskLongPress: _select,
                                ),
                                const SizedBox(height: 12),
                              ],
                            ],
                          ),
                        ),
                ),
                if (plan != null)
                  _AddTaskBar(onTap: () => _openTaskForm(context, ref)),
              ],
            ),
            if (_selected != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: AppActionBar(
                  title: _selected!.title,
                  actions: <AppAction>[
                    AppAction(
                      id: 'reschedule',
                      label: '改日期',
                      enabled: !state.planExpired,
                      onTap: _rescheduleSelected,
                    ),
                    AppAction(
                      id: 'rename',
                      label: '编辑',
                      onTap: _editSelected,
                    ),
                    AppAction(
                      id: 'delete',
                      label: '删除',
                      destructive: true,
                      onTap: _deleteSelected,
                    ),
                  ],
                  onClose: _clearSelection,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 状态行：过期提示、越界夹取提示、当天重排提示，按各自触发条件出现。
  static List<String> _noticesOf(PlanState state) {
    if (state.planExpired) {
      return <String>[PlanAdjustCopy.expiredNotice];
    }
    return <String>[
      if (state.clampedCount > 0) PlanAdjustCopy.clampedNotice(state.clampedCount),
      if (state.rescheduledToday) PlanAdjustCopy.reorderedNotice,
    ];
  }
}

/// 右上「更多」：原型用三点图标，语义标签仍为「更多」（SPEC M7 2.2）。
class _MoreButton extends StatelessWidget {
  const _MoreButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '更多',
      child: GestureDetector(
        key: const ValueKey<String>('plan-more-button'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: const SizedBox(
          width: 56,
          height: 56,
          child: Center(
            child: Icon(
              LucideIcons.moreHorizontal,
              size: 24,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailPhaseCard extends StatelessWidget {
  const _DetailPhaseCard({
    required this.group,
    required this.phaseNumber,
    required this.selectedId,
    required this.onTaskLongPress,
  });

  final PlanPhaseGroup group;
  final int phaseNumber;
  final int? selectedId;
  final ValueChanged<PlanTaskEntry> onTaskLongPress;

  @override
  Widget build(BuildContext context) {
    final String title = group.name.isEmpty
        ? '第 $phaseNumber 阶段'
        : '第 $phaseNumber 阶段 · ${group.name}';

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(title, style: AppTextStyles.navEmphasis),
          const SizedBox(height: 4),
          Text(group.rangeLabel, style: AppTextStyles.auxiliaryTertiary),
          const SizedBox(height: 12),
          for (final PlanTaskEntry task in group.tasks)
            _TaskRow(
              task: task,
              showDivider: true,
              selected: task.id == selectedId,
              onLongPress: onTaskLongPress,
            ),
        ],
      ),
    );
  }
}

/// 任务行：已打卡（done）锁定、不可长按；其余长按浮出操作条（SPEC M10 2.2）。
class _TaskRow extends StatelessWidget {
  const _TaskRow({
    required this.task,
    required this.showDivider,
    required this.onLongPress,
    this.selected = false,
  });

  final PlanTaskEntry task;
  final bool showDivider;
  final ValueChanged<PlanTaskEntry> onLongPress;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final bool interactive = task.status != CheckinStatus.done;
    final Widget content = Column(
      children: <Widget>[
        if (showDivider) Container(height: 1, color: AppColors.divider),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: <Widget>[
              Text(
                AppDate.short(task.date),
                style: AppTextStyles.auxiliaryTertiary,
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(task.title, style: AppTextStyles.body)),
              const SizedBox(width: 12),
              Text(
                task.status.label,
                style: AppTextStyles.auxiliary.copyWith(
                  color: _statusColor(task.status),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    if (!interactive) {
      return content;
    }
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        key: ValueKey<String>('plan-task-${task.id}'),
        behavior: HitTestBehavior.opaque,
        onLongPress: () => onLongPress(task),
        child: Container(
          decoration: BoxDecoration(
            color: selected ? AppColors.bg : null,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: selected
                ? Border.all(color: AppColors.primaryDeep, width: 2)
                : null,
            boxShadow: selected ? AppShadows.selected : null,
          ),
          child: content,
        ),
      ),
    );
  }

  static Color _statusColor(CheckinStatus status) {
    return switch (status) {
      CheckinStatus.done => AppColors.primaryDeep,
      CheckinStatus.partial => AppColors.textSecondary,
      CheckinStatus.pending => AppColors.textTertiary,
    };
  }
}

/// 底部固定「添加任务」：浏览页不放主按钮，用次按钮样式（DESIGN 7.1）。
class _AddTaskBar extends StatelessWidget {
  const _AddTaskBar({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.bgGroup,
      padding: EdgeInsets.fromLTRB(
        AppSpacing.page,
        12,
        AppSpacing.page,
        AppSpacing.section + MediaQuery.paddingOf(context).bottom,
      ),
      child: Semantics(
        button: true,
        child: GestureDetector(
          key: const ValueKey<String>('plan-add-task'),
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.bg,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: AppColors.divider),
            ),
            child: Text(
              '添加任务',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.primaryDeep,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _PlanAction { reorder, regenerate }

@immutable
class _TaskFormValue {
  const _TaskFormValue({required this.title, required this.date});

  final String title;
  final String date;
}

/// 改期：只给「今天 ~ 截止日」，不提供过去日期（SPEC M7 2.3）。
Future<void> _rescheduleTask(
  BuildContext context,
  WidgetRef ref,
  PlanTaskEntry task,
) async {
  final PlanState state = ref.read(planControllerProvider);
  final ActivePlan? plan = state.plan;
  if (plan == null || state.planExpired) {
    return;
  }
  final String? picked = await showAppDatePicker(
    context,
    initialDate: task.date,
    title: '改到其他日期',
    firstDate: state.today,
    lastDate: plan.ddl,
  );
  if (picked == null || picked == task.date) {
    return;
  }
  await ref
      .read(planControllerProvider.notifier)
      .moveTask(taskId: task.id, date: picked);
}

Future<void> _editTask(
  BuildContext context,
  WidgetRef ref,
  PlanTaskEntry task,
) async {
  final PlanState state = ref.read(planControllerProvider);
  final ActivePlan? plan = state.plan;
  if (plan == null) {
    return;
  }
  final _TaskFormValue? value = await showModalBottomSheet<_TaskFormValue>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (BuildContext context) => _TaskFormSheet(
      title: '编辑任务',
      initialTitle: task.title,
      initialDate: task.date,
      submitLabel: '保存',
      firstDate: state.today,
      lastDate: plan.ddl,
      rangeAvailable: !state.planExpired,
    ),
  );
  if (value == null || !context.mounted) {
    return;
  }
  final PlanController controller = ref.read(planControllerProvider.notifier);
  if (value.date != task.date) {
    final PlanAdjustOutcome moved = await controller.moveTask(
      taskId: task.id,
      date: value.date,
    );
    if (moved != PlanAdjustOutcome.done) {
      return;
    }
  }
  if (value.title != task.title) {
    await controller.renameTask(taskId: task.id, title: value.title);
  }
}

Future<void> _deleteTask(
  BuildContext context,
  WidgetRef ref,
  PlanTaskEntry task,
) async {
  final bool? confirmed = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (BuildContext context) => _DeleteConfirmSheet(task: task),
  );
  if (confirmed != true || !context.mounted) {
    return;
  }
  await ref.read(planControllerProvider.notifier).deleteTask(taskId: task.id);
}

Future<void> _openTaskForm(BuildContext context, WidgetRef ref) async {
  final PlanState state = ref.read(planControllerProvider);
  final ActivePlan? plan = state.plan;
  if (plan == null) {
    return;
  }
  // 截止日已过时范围为空，新增没有合法日期，直接提示过期（DESIGN 6.3）。
  if (state.planExpired) {
    ref.read(toastControllerProvider.notifier).show(PlanAdjustCopy.expired);
    return;
  }
  final _TaskFormValue? value = await showModalBottomSheet<_TaskFormValue>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (BuildContext context) => _TaskFormSheet(
      title: '添加任务',
      initialTitle: '',
      initialDate: state.today,
      submitLabel: '添加',
      firstDate: state.today,
      lastDate: plan.ddl,
    ),
  );
  if (value == null || !context.mounted) {
    return;
  }
  await ref
      .read(planControllerProvider.notifier)
      .addTask(title: value.title, date: value.date);
}

/// 计划级「更多」：按进度重排 / 重新生成（重新生成仍走原有覆盖流程）。
Future<void> _openPlanMoreSheet(BuildContext context, WidgetRef ref) async {
  final _PlanAction? action = await showModalBottomSheet<_PlanAction>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (BuildContext context) => const _PlanMoreSheet(),
  );
  if (action == null || !context.mounted) {
    return;
  }
  switch (action) {
    case _PlanAction.reorder:
      await ref.read(planControllerProvider.notifier).reorderByProgress();
    case _PlanAction.regenerate:
      context.go('/plan/new');
  }
}

/// DESIGN.md 6.10 底部弹层外框：白色、顶部圆角 20、把手 32×4、含安全区。
class _SheetContainer extends StatelessWidget {
  const _SheetContainer({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
      ),
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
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
            ...children,
          ],
        ),
      ),
    );
  }
}

/// 计划级更多弹层：按进度重排 / 重新生成 / 取消。
class _PlanMoreSheet extends StatelessWidget {
  const _PlanMoreSheet();

  @override
  Widget build(BuildContext context) {
    return _SheetContainer(
      children: <Widget>[
        const SizedBox(height: 8),
        _SheetActionRow(
          actionKey: const ValueKey<String>('plan-action-reorder'),
          icon: LucideIcons.arrowUpDown,
          label: '按进度重排',
          showDivider: false,
          onTap: () => Navigator.of(context).pop(_PlanAction.reorder),
        ),
        _SheetActionRow(
          actionKey: const ValueKey<String>('plan-action-regenerate'),
          icon: LucideIcons.sparkles,
          label: '重新生成',
          onTap: () => Navigator.of(context).pop(_PlanAction.regenerate),
        ),
        _SheetCancelRow(
          actionKey: const ValueKey<String>('plan-action-cancel'),
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _SheetActionRow extends StatelessWidget {
  const _SheetActionRow({
    required this.actionKey,
    required this.icon,
    required this.label,
    required this.onTap,
    this.showDivider = true,
  });

  final Key actionKey;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: actionKey,
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        children: <Widget>[
          if (showDivider) Container(height: 1, color: AppColors.divider),
          SizedBox(
            height: 56,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: <Widget>[
                  Icon(icon, size: 20, color: AppColors.textSecondary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(label, style: AppTextStyles.body),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetCancelRow extends StatelessWidget {
  const _SheetCancelRow({required this.actionKey, required this.onTap});

  final Key actionKey;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: GestureDetector(
        key: actionKey,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Center(
            child: Text(
              '取消',
              style: AppTextStyles.body.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 删除二次确认：复用底部弹层，文案写明不可恢复，主按钮用 error 底（DESIGN 6.19）。
class _DeleteConfirmSheet extends StatelessWidget {
  const _DeleteConfirmSheet({required this.task});

  final PlanTaskEntry task;

  @override
  Widget build(BuildContext context) {
    return _SheetContainer(
      children: <Widget>[
        const SizedBox(height: 12),
        const Text('删除这项任务', style: AppTextStyles.navEmphasis),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            '删除后不可恢复',
            textAlign: TextAlign.center,
            style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
          ),
        ),
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
          child: AppPrimaryButton(
            label: '删除',
            expand: true,
            background: AppColors.error,
            foreground: AppColors.bg,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: GestureDetector(
            key: const ValueKey<String>('delete-cancel'),
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(context).pop(false),
            child: SizedBox(
              height: 48,
              child: Center(
                child: Text(
                  '取消',
                  style: AppTextStyles.body.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 编辑 / 新增共用的表单弹层：标题 + 日期，阶段由日期推导（SPEC M7 2.4、2.5）。
class _TaskFormSheet extends StatefulWidget {
  const _TaskFormSheet({
    required this.title,
    required this.initialTitle,
    required this.initialDate,
    required this.submitLabel,
    required this.firstDate,
    required this.lastDate,
    this.rangeAvailable = true,
  });

  final String title;
  final String initialTitle;
  final String initialDate;
  final String submitLabel;
  final String firstDate;
  final String lastDate;

  /// 截止日已过时没有可选范围：日期行置灰显示「计划已过期」，点击无反应。
  final bool rangeAvailable;

  @override
  State<_TaskFormSheet> createState() => _TaskFormSheetState();
}

class _TaskFormSheetState extends State<_TaskFormSheet> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialTitle,
  );
  late String _date = widget.initialDate;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final String? picked = await showAppDatePicker(
      context,
      initialDate: _date,
      title: '选择日期',
      firstDate: widget.firstDate,
      lastDate: widget.lastDate,
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() => _date = picked);
  }

  void _submit() {
    final String title = PlanController.normalizeTitle(_controller.text);
    if (title.isEmpty) {
      setState(() => _error = PlanAdjustCopy.invalidTitle);
      return;
    }
    Navigator.of(context).pop(_TaskFormValue(title: title, date: _date));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
      ),
      padding: EdgeInsets.only(
        bottom:
            MediaQuery.paddingOf(context).bottom +
            MediaQuery.viewInsetsOf(context).bottom,
      ),
      decoration: const BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheetTop),
        ),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: Container(
                width: 32,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              widget.title,
              textAlign: TextAlign.center,
              style: AppTextStyles.navEmphasis,
            ),
            const SizedBox(height: 16),
            AppTextField(
              label: '任务',
              hint: '例如：背单词 Unit 1–2',
              controller: _controller,
              maxLength: PlanController.titleMaxLength,
              errorText: _error,
              onChanged: (_) {
                if (_error != null) {
                  setState(() => _error = null);
                }
              },
            ),
            const SizedBox(height: 16),
            GestureDetector(
              key: const ValueKey<String>('task-form-date'),
              behavior: HitTestBehavior.opaque,
              onTap: widget.rangeAvailable ? _pickDate : null,
              child: Container(
                height: 56,
                decoration: const BoxDecoration(
                  border: Border(
                    top: BorderSide(color: AppColors.divider),
                    bottom: BorderSide(color: AppColors.divider),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    const Text('日期', style: AppTextStyles.body),
                    const Spacer(),
                    Text(
                      widget.rangeAvailable
                          ? AppDate.monthDay(_date)
                          : '计划已过期',
                      style: AppTextStyles.body.copyWith(
                        color: widget.rangeAvailable
                            ? AppColors.textSecondary
                            : AppColors.textTertiary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      LucideIcons.chevronRight,
                      size: 20,
                      color: widget.rangeAvailable
                          ? AppColors.textTertiary
                          : AppColors.divider,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            AppPrimaryButton(
              label: widget.submitLabel,
              expand: true,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
