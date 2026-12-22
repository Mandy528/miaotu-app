import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/ui/app_date_picker_sheet.dart';
import '../../../core/ui/app_primary_button.dart';
import '../../../core/ui/app_text_field.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../../../core/utils/date_format.dart';
import '../../profile/application/ai_config_focus.dart';
import '../application/plan_controller.dart';

/// P-08 需求输入：考试内容 + 截止日期 → 生成计划（Mock AI）。
/// 「补充说明」为可选描述，方向咨询转过来时预填结论与准备路径（SPEC M9 2.3）。
class PlanInputPage extends ConsumerStatefulWidget {
  const PlanInputPage({
    super.key,
    this.initialExamContent = '',
    this.initialNote = '',
  });

  /// 预填的考试内容：方向咨询转计划时是使用者问的方向原话。
  final String initialExamContent;

  /// 预填的补充说明：方向咨询转计划时是结论与准备路径。
  final String initialNote;

  @override
  ConsumerState<PlanInputPage> createState() => _PlanInputPageState();
}

class _PlanInputPageState extends ConsumerState<PlanInputPage> {
  late final TextEditingController _examController = TextEditingController(
    text: widget.initialExamContent,
  );
  late final TextEditingController _noteController = TextEditingController(
    text: widget.initialNote,
  );
  String? _ddl;
  String? _examError;
  String? _ddlError;

  @override
  void dispose() {
    _examController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDdl() async {
    final String? picked = await showAppDatePicker(
      context,
      initialDate: _ddl ?? AppDate.today(),
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() {
      _ddl = picked;
      _ddlError = null;
    });
  }

  Future<void> _submit() async {
    final String examContent = _examController.text.trim();
    final String? ddl = _ddl;
    final String? examError = examContent.isEmpty ? '请输入考试内容' : null;
    final String? ddlError = ddl == null ? '请选择截止日期' : null;
    setState(() {
      _examError = examError;
      _ddlError = ddlError;
    });
    if (examError != null || ddlError != null || ddl == null) {
      return;
    }
    final PlanSubmitResult result = await ref
        .read(planControllerProvider.notifier)
        .startGeneration(PlanRequest(examContent: examContent, ddl: ddl));
    if (!mounted) {
      return;
    }
    if (result == PlanSubmitResult.needsAiConfig) {
      // 未配置：提示后跳「我的」，已填内容原样保留（SPEC M4 2.1）。
      guideToAiConfig(context, ref);
      return;
    }
    context.push('/plan/generating');
  }

  @override
  Widget build(BuildContext context) {
    final bool hasPlan = ref.watch(
      planControllerProvider.select((PlanState state) => state.hasPlan),
    );

    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          AppTopNav(
            title: '生成学习计划',
            onBack: () =>
                context.canPop() ? context.pop() : context.go('/plan'),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                8,
                AppSpacing.page,
                24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (hasPlan) ...<Widget>[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(AppRadius.control),
                      ),
                      child: Text(
                        '已有一份计划，采纳新计划后会覆盖它',
                        style: AppTextStyles.auxiliary,
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                  AppTextField(
                    key: const ValueKey<String>('plan-exam-field'),
                    label: '考试内容',
                    hint: '例如：考研英语一，重点阅读和翻译',
                    controller: _examController,
                    maxLines: null,
                    minLines: null,
                    height: 96,
                    textAlignVertical: TextAlignVertical.top,
                    errorText: _examError,
                    onChanged: (_) {
                      if (_examError != null) {
                        setState(() => _examError = null);
                      }
                    },
                  ),
                  const SizedBox(height: 20),
                  AppTextField(
                    key: const ValueKey<String>('plan-note-field'),
                    label: '补充说明',
                    hint: '可选：补一句重点，比如基础情况、每天能学多久',
                    controller: _noteController,
                    maxLines: null,
                    minLines: null,
                    height: 96,
                    textAlignVertical: TextAlignVertical.top,
                  ),
                  const SizedBox(height: 20),
                  Text('截止日期', style: AppTextStyles.auxiliary),
                  const SizedBox(height: 8),
                  _DdlRow(value: _ddl, onTap: _pickDdl),
                  if (_ddlError != null) ...<Widget>[
                    const SizedBox(height: 8),
                    Text(
                      _ddlError!,
                      style: AppTextStyles.auxiliary.copyWith(
                        color: AppColors.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.page,
              8,
              AppSpacing.page,
              AppSpacing.page,
            ),
            decoration: const BoxDecoration(
              color: AppColors.bg,
              border: Border(top: BorderSide(color: AppColors.divider)),
            ),
            child: AppPrimaryButton(
              label: '生成计划',
              expand: true,
              onPressed: _submit,
            ),
          ),
        ],
      ),
    );
  }
}

/// DESIGN.md 6.3 日期选择行：左侧图标 + 日期值 + 箭头，点击弹出底部日历。
class _DdlRow extends StatelessWidget {
  const _DdlRow({required this.value, required this.onTap});

  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '截止日期',
      child: GestureDetector(
        key: const ValueKey<String>('plan-ddl-row'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: AppColors.bg,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(color: AppColors.divider),
          ),
          child: Row(
            children: <Widget>[
              const Icon(
                LucideIcons.calendar,
                size: 20,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  value == null ? '选择日期' : AppDate.monthDay(value!),
                  style: AppTextStyles.body.copyWith(
                    color: value == null
                        ? AppColors.textTertiary
                        : AppColors.textPrimary,
                  ),
                ),
              ),
              const Icon(
                LucideIcons.chevronRight,
                size: 16,
                color: AppColors.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
