import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/ui/app_date_range_picker_sheet.dart';
import '../../../core/ui/app_demo_banner.dart';
import '../../../core/ui/app_primary_button.dart';
import '../../../core/ui/app_text_field.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../../../core/utils/date_format.dart';
import '../../profile/application/ai_config_controller.dart';
import '../../profile/application/ai_config_focus.dart';
import '../application/plan_controller.dart';

/// P-08 需求输入：考试内容 + 计划周期 → 生成计划（Mock AI）。
/// 「补充说明」为可选描述，方向咨询转过来时预填结论与准备路径（SPEC M9 2.3）。
/// 计划周期只在输入层：生成与落库仍只用一个截止日期，取区间终点（SPEC M10 2.1）。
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
  /// 计划周期上限：今天起 1–180 天（SPEC M10 2.1）。
  static const int _maxSpanDays = 180;

  late final TextEditingController _examController = TextEditingController(
    text: widget.initialExamContent,
  );
  late final TextEditingController _noteController = TextEditingController(
    text: widget.initialNote,
  );

  /// 默认今天至 30 天后；起点不落库，只有 [AppDateRange.end] 进入生成请求。
  AppDateRange _period = AppDateRange(
    start: AppDate.today(),
    end: AppDate.addDays(AppDate.today(), 30),
  );
  String? _examError;

  @override
  void dispose() {
    _examController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  bool get _periodValid {
    final int days = _period.days;
    return days >= 1 &&
        days <= _maxSpanDays &&
        _period.start.compareTo(AppDate.today()) >= 0;
  }

  Future<void> _pickPeriod() async {
    final AppDateRange? picked = await showAppDateRangePicker(
      context,
      initial: _period,
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() => _period = picked);
  }

  Future<void> _submit() async {
    final String examContent = _examController.text.trim();
    final String? examError = examContent.isEmpty ? '请输入考试内容' : null;
    setState(() => _examError = examError);
    if (examError != null || !_periodValid) {
      return;
    }
    final PlanSubmitResult result = await ref
        .read(planControllerProvider.notifier)
        .startGeneration(
          // 只落区间终点：库里仍只有一个截止日期，不加起点字段（SPEC M10 2.1）。
          PlanRequest(examContent: examContent, ddl: _period.end),
        );
    if (!mounted) {
      return;
    }
    if (result == PlanSubmitResult.started || result == PlanSubmitResult.queued) {
      context.push('/plan/generating');
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool hasPlan = ref.watch(
      planControllerProvider.select((PlanState state) => state.hasPlan),
    );
    // 未配置 Key 时固定置顶标注条，生成走演示样本（SPEC M11 2.3）。
    final bool demoMode = ref.watch(aiDemoModeProvider);

    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          AppTopNav(
            title: '生成学习计划',
            onBack: () =>
                context.canPop() ? context.pop() : context.go('/plan'),
          ),
          if (demoMode)
            AppDemoBanner(onConfigure: () => openAiConfig(context, ref)),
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
                  _PeriodRow(
                    range: _period,
                    valid: _periodValid,
                    onTap: _pickPeriod,
                  ),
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
              key: const ValueKey<String>('plan-submit'),
              label: '生成计划',
              expand: true,
              enabled: _periodValid,
              onPressed: _submit,
            ),
          ),
        ],
      ),
    );
  }
}

/// DESIGN.md 6.20 计划周期行：左侧标签 15、右侧区间值 15、最右日历图标 18。
class _PeriodRow extends StatelessWidget {
  const _PeriodRow({
    required this.range,
    required this.valid,
    required this.onTap,
  });

  final AppDateRange range;
  final bool valid;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: valid,
      label: '计划周期',
      child: GestureDetector(
        key: const ValueKey<String>('plan-period-row'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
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
              const Text('计划周期', style: AppTextStyles.body),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  range.label,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.body.copyWith(
                    color: valid
                        ? AppColors.textSecondary
                        : AppColors.textTertiary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                LucideIcons.calendar,
                size: 18,
                color: AppColors.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
