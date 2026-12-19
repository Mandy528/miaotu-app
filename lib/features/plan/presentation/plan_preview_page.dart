import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_confirm_dialog.dart';
import '../../../core/ui/app_date_picker_sheet.dart';
import '../../../core/ui/app_primary_button.dart';
import '../../../core/ui/app_toast.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../../../core/utils/date_format.dart';
import '../application/plan_controller.dart';
import '../domain/plan_draft_model.dart';

/// P-10 预览编辑：按阶段展示任务，就地改标题与日期，底部采纳。
class PlanPreviewPage extends ConsumerWidget {
  const PlanPreviewPage({super.key});

  void _exit(BuildContext context, WidgetRef ref) {
    ref.read(planControllerProvider.notifier).discardDraft();
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/plan');
    }
  }

  Future<void> _adopt(BuildContext context, WidgetRef ref) async {
    final PlanController controller = ref.read(planControllerProvider.notifier);
    final PlanState state = ref.read(planControllerProvider);
    final PlanRequest? request = state.request;
    if (state.draft == null || request == null) {
      return;
    }
    if (request.ddl.compareTo(state.today) < 0) {
      ref.read(toastControllerProvider.notifier).show('截止日期已过，请返回重新生成');
      return;
    }

    if (state.hasPlan) {
      final bool confirmed = await showAppConfirmDialog(
        context,
        title: '替换现有计划？',
        message: '采纳后，现有计划与打卡记录将被删除，且无法恢复。',
        confirmLabel: '确认替换',
      );
      if (!confirmed || !context.mounted) {
        return;
      }
    }

    final AdoptResult result = await controller.adopt();
    if (!context.mounted) {
      return;
    }
    switch (result) {
      case AdoptResult.adopted:
        ref.read(toastControllerProvider.notifier).show('计划已生成');
        context.go('/plan');
        return;
      case AdoptResult.expired:
        ref.read(toastControllerProvider.notifier).show('截止日期已过，请返回重新生成');
        return;
      case AdoptResult.failed:
        ref.read(toastControllerProvider.notifier).show('计划保存失败，请重试');
        return;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PlanDraftModel? draft = ref.watch(
      planControllerProvider.select((PlanState state) => state.draft),
    );

    return PopScope<void>(
      onPopInvokedWithResult: (bool didPop, void result) {
        if (didPop) {
          // 路由出栈时可能处于构建阶段，延迟到微任务里丢弃草案。
          Future<void>.microtask(
            () => ref.read(planControllerProvider.notifier).discardDraft(),
          );
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.bgGroup,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: <Widget>[
              AppTopNav(title: '预览计划', onBack: () => _exit(context, ref)),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => FocusScope.of(context).unfocus(),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.page,
                      AppSpacing.page,
                      AppSpacing.page,
                      AppSpacing.section,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (draft != null)
                          for (
                            int index = 0;
                            index < draft.phases.length;
                            index++
                          ) ...<Widget>[
                            _DraftPhaseCard(
                              phase: draft.phases[index],
                              phaseIndex: index,
                            ),
                            const SizedBox(height: 12),
                          ],
                      ],
                    ),
                  ),
                ),
              ),
              Container(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  8,
                  AppSpacing.page,
                  AppSpacing.page + MediaQuery.paddingOf(context).bottom,
                ),
                decoration: const BoxDecoration(
                  color: AppColors.bg,
                  border: Border(top: BorderSide(color: AppColors.divider)),
                ),
                child: AppPrimaryButton(
                  label: '采纳计划',
                  expand: true,
                  onPressed: () => _adopt(context, ref),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DraftPhaseCard extends StatelessWidget {
  const _DraftPhaseCard({required this.phase, required this.phaseIndex});

  final PlanDraftPhase phase;
  final int phaseIndex;

  @override
  Widget build(BuildContext context) {
    final String title = phase.name.isEmpty
        ? '第 ${phaseIndex + 1} 阶段'
        : '第 ${phaseIndex + 1} 阶段 · ${phase.name}';
    final List<String> dates = <String>[
      for (final PlanDraftTask task in phase.tasks) task.date,
    ]..sort();

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(title, style: AppTextStyles.navEmphasis),
          if (dates.isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              AppDate.rangeLabel(dates.first, dates.last),
              style: AppTextStyles.auxiliaryTertiary,
            ),
          ],
          const SizedBox(height: 12),
          for (int index = 0; index < phase.tasks.length; index++)
            _EditableTaskRow(
              key: ValueKey<String>('draft-task-$phaseIndex-$index'),
              phaseIndex: phaseIndex,
              taskIndex: index,
              task: phase.tasks[index],
              showDivider: true,
            ),
        ],
      ),
    );
  }
}

/// 就地编辑：点击铅笔 → 当前行变输入框 + 日期按钮；失焦或点其他位置保存回草案。
class _EditableTaskRow extends ConsumerStatefulWidget {
  const _EditableTaskRow({
    super.key,
    required this.phaseIndex,
    required this.taskIndex,
    required this.task,
    required this.showDivider,
  });

  final int phaseIndex;
  final int taskIndex;
  final PlanDraftTask task;
  final bool showDivider;

  @override
  ConsumerState<_EditableTaskRow> createState() => _EditableTaskRowState();
}

class _EditableTaskRowState extends ConsumerState<_EditableTaskRow> {
  final TextEditingController _titleController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _titleController.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (!_focusNode.hasFocus) {
      _commit();
    }
  }

  void _beginEdit() {
    _titleController.text = widget.task.title;
    setState(() => _editing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
  }

  void _commit() {
    if (!_editing) {
      return;
    }
    final String title = _titleController.text.trim();
    if (mounted) {
      setState(() => _editing = false);
    }
    if (title.isNotEmpty && title != widget.task.title) {
      ref
          .read(planControllerProvider.notifier)
          .updateDraftTask(
            phaseIndex: widget.phaseIndex,
            taskIndex: widget.taskIndex,
            title: title,
          );
    }
  }

  Future<void> _pickDate() async {
    // 选日期前先把标题写回草案，避免打开弹层后标题未提交。
    _commit();
    final String? picked = await showAppDatePicker(
      context,
      initialDate: widget.task.date,
    );
    if (picked == null || !mounted || picked == widget.task.date) {
      return;
    }
    ref
        .read(planControllerProvider.notifier)
        .updateDraftTask(
          phaseIndex: widget.phaseIndex,
          taskIndex: widget.taskIndex,
          date: picked,
        );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        if (widget.showDivider) Container(height: 1, color: AppColors.divider),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: _editing ? _buildEditor() : _buildRow(),
        ),
      ],
    );
  }

  Widget _buildRow() {
    return Row(
      children: <Widget>[
        Text(
          AppDate.short(widget.task.date),
          style: AppTextStyles.auxiliaryTertiary,
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(widget.task.title, style: AppTextStyles.body)),
        const SizedBox(width: 12),
        Semantics(
          button: true,
          label: '编辑任务',
          child: GestureDetector(
            key: ValueKey<String>(
              'edit-task-${widget.phaseIndex}-${widget.taskIndex}',
            ),
            behavior: HitTestBehavior.opaque,
            onTap: _beginEdit,
            child: const Icon(
              LucideIcons.pencil,
              size: 18,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEditor() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          height: 36,
          child: TextField(
            controller: _titleController,
            focusNode: _focusNode,
            style: AppTextStyles.body,
            cursorColor: AppColors.primaryDeep,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _commit(),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              filled: true,
              fillColor: AppColors.bg,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.control),
                borderSide: const BorderSide(
                  color: AppColors.primary,
                  width: 1.5,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.control),
                borderSide: const BorderSide(
                  color: AppColors.primary,
                  width: 1.5,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Semantics(
          button: true,
          label: '修改日期',
          child: GestureDetector(
            key: ValueKey<String>(
              'edit-task-date-${widget.phaseIndex}-${widget.taskIndex}',
            ),
            behavior: HitTestBehavior.opaque,
            onTap: _pickDate,
            child: Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: AppColors.bg,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(color: AppColors.divider),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Icon(
                    LucideIcons.calendar,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    AppDate.short(widget.task.date),
                    style: AppTextStyles.auxiliary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
