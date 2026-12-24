import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../core/media/question_image_picker.dart';
import '../../../core/network/ai_failure.dart';
import '../../../core/submission/submission_failure.dart';
import '../../../core/ui/app_confirm_dialog.dart';
import '../../../core/ui/app_demo_banner.dart';
import '../../../core/ui/app_ip_image.dart';
import '../../../core/ui/app_toast.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../../plan/application/plan_controller.dart';
import '../../profile/application/ai_config_controller.dart';
import '../../profile/application/ai_config_focus.dart';
import '../../wrong_book/application/wrong_book_controller.dart';
import '../../wrong_book/domain/wrong_question.dart';
import '../application/qa_controller.dart';
import '../domain/qa_message.dart';
import 'widgets/category_sheet.dart';
import 'widgets/direction_answer_card.dart';
import 'widgets/qa_answer_card.dart';
import 'widgets/qa_input_bar.dart';
import 'widgets/qa_message_bubble.dart';

/// P-02 答疑（SPEC M3 2.2）：空态 → 对话中 → 解答中，底部常驻输入栏。
class QaPage extends ConsumerStatefulWidget {
  const QaPage({super.key});

  @override
  ConsumerState<QaPage> createState() => _QaPageState();
}

class _QaPageState extends ConsumerState<QaPage> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    // 输入为空时发送按钮置灰，输入变化即重算。
    _input.addListener(_onInputChanged);
  }

  @override
  void dispose() {
    _input.removeListener(_onInputChanged);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// 发送可用性随时跟随输入内容与解答状态。
  void _onInputChanged() {
    setState(() {});
  }

  Future<void> _send() async {
    final String text = _input.text;
    if (text.trim().isEmpty || ref.read(qaControllerProvider).answering) {
      return;
    }
    // 先清空输入，未配置时再原样填回，保证返回时内容还在（AC-02）。
    _input.clear();
    setState(() {});
    final QaSendResult result = await ref
        .read(qaControllerProvider.notifier)
        .sendText(text);
    if (!mounted) {
      return;
    }
    switch (result) {
      case QaSendResult.ignored:
        _input.text = text;
        setState(() {});
        return;
      case QaSendResult.sent:
      case QaSendResult.queued:
        _scrollToLatest();
    }
  }

  Future<void> _pick(QuestionImageSource source) async {
    if (ref.read(qaControllerProvider).answering) {
      return;
    }
    final PickedQuestionImage? picked = await ref
        .read(appDependenciesProvider)
        .imagePicker
        .pick(source);
    if (picked == null || !mounted) {
      return;
    }
    final QaSendResult result = await ref
        .read(qaControllerProvider.notifier)
        .sendImage(
          bytes: picked.bytes,
          source: source == QuestionImageSource.camera
              ? WrongQuestionSource.photo
              : WrongQuestionSource.album,
        );
    if (!mounted) {
      return;
    }
    if (result != QaSendResult.ignored) {
      _scrollToLatest();
    }
  }

  /// 录入错题库：先取最新分类，再打开选择/新建弹层；成功用 Toast 提示分类名。
  Future<void> _collect(QaAnswerMessage message) async {
    await ref.read(wrongBookControllerProvider.notifier).reload();
    if (!mounted) {
      return;
    }
    final String? categoryName = await showCategorySheet(
      context,
      draft: message.toDraft(),
    );
    if (categoryName == null || !mounted) {
      return;
    }
    ref.read(toastControllerProvider.notifier).show('已加入「$categoryName」');
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) {
        return;
      }
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  /// 用它生成计划：已有计划先走替换确认，确认后带预填进需求输入（SPEC M9 2.3）。
  Future<void> _generatePlanFrom(DirectionAnswerMessage message) async {
    final bool hasPlan = ref.read(
      planControllerProvider.select((PlanState state) => state.hasPlan),
    );
    if (hasPlan) {
      final bool confirmed = await showAppConfirmDialog(
        context,
        title: '替换现有计划？',
        message: '采纳新计划后，现有计划与打卡记录将被删除，且无法恢复。',
        confirmLabel: '确认替换',
      );
      if (!confirmed || !mounted) {
        return;
      }
    }
    // 只做预填：截止日期不预填，仍由用户在需求输入页自己选。
    final String location = Uri(
      path: '/plan/new',
      queryParameters: <String, String>{
        'exam': message.planExamContent,
        'note': message.planNote,
      },
    ).toString();
    context.go(location);
  }

  @override
  Widget build(BuildContext context) {
    final QaState state = ref.watch(qaControllerProvider);
    final bool canSend = _input.text.trim().isNotEmpty && !state.answering;
    // 未配置 Key 时固定置顶标注条，且不发起任何真实请求（SPEC M11 2.3）。
    final bool demoMode = ref.watch(aiDemoModeProvider);
    // 只有最新一条方向回答卡显示「用它生成计划」（SPEC M9 2.2）。
    final int latestDirectionIndex = state.messages.lastIndexWhere(
      (QaMessage message) => message is DirectionAnswerMessage,
    );

    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          AppTopNav(title: state.direction ? '方向咨询' : '答疑'),
          if (demoMode)
            AppDemoBanner(onConfigure: () => openAiConfig(context, ref)),
          if (state.direction) const _DirectionNotice(),
          Expanded(
            child: state.isEmpty
                ? _QaEmptyState(
                    showDirectionEntry: !state.direction,
                    onDirection: () => ref
                        .read(qaControllerProvider.notifier)
                        .enterDirection(),
                  )
                : ColoredBox(
                    color: AppColors.bgGroup,
                    child: ListView.separated(
                      controller: _scroll,
                      padding: const EdgeInsets.all(AppSpacing.page),
                      itemCount: state.messages.length,
                      separatorBuilder: (BuildContext context, int index) =>
                          const SizedBox(height: 12),
                      itemBuilder: (BuildContext context, int index) {
                        return _buildMessage(
                          state.messages[index],
                          showPlanButton: index == latestDirectionIndex,
                        );
                      },
                    ),
                  ),
          ),
          ColoredBox(
            key: const ValueKey<String>('qa-input-area'),
            // 对话区为灰底时，输入区外侧也保持灰底，避免容器下方露出白色底条。
            color: state.isEmpty ? AppColors.bg : AppColors.bgGroup,
            child: QaInputBar(
              controller: _input,
              canSend: canSend,
              onSend: _send,
              onPickCamera: () => _pick(QuestionImageSource.camera),
              onPickAlbum: () => _pick(QuestionImageSource.album),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessage(
    QaMessage message, {
    required bool showPlanButton,
  }) {
    switch (message) {
      case QaUserMessage(
        :final String text,
        :final imageBytes,
        :final imageKey,
      ):
        if (imageBytes != null) {
          return QaUserImageBubble(
            imageKey: imageKey ?? 'qa-image',
            bytes: imageBytes,
          );
        }
        return QaUserTextBubble(text: text);
      case QaPendingMessage():
        return const QaPendingBubble();
      case QaQueuedMessage():
        return const QaQueuedBubble();
      case QaAnswerMessage():
        return QaAnswerCard(
          answer: message.answer,
          onCollect: () => _collect(message),
        );
      case DirectionAnswerMessage():
        return DirectionAnswerCard(
          answer: message.answer,
          showPlanButton: showPlanButton,
          onGeneratePlan: () => _generatePlanFrom(message),
        );
      case QaErrorMessage(:final String reason, :final AiFailureKind? kind):
        return QaErrorBubble(
          reason: reason,
          onRetry: () => ref.read(qaControllerProvider.notifier).retry(),
          actionLabel: _actionLabel(kind),
          onAction: _actionLabel(kind) == null
              ? null
              : () => openAiConfig(context, ref),
          showRetry: kind != AiFailureKind.modelNotFound,
        );
    }
  }

  /// 错误卡上的去向：Key 与模型名问题去配置，限流去换模型（SPEC M11 2.6）。
  static String? _actionLabel(AiFailureKind? kind) {
    if (kind == null) {
      return null;
    }
    if (AiFailureActions.needsConfigure(kind)) {
      return AiFailureActions.label(AiFailureAction.configure);
    }
    if (AiFailureActions.needsChangeModel(kind)) {
      return AiFailureActions.label(AiFailureAction.changeModel);
    }
    return null;
  }
}

/// DESIGN.md 6.17 方向模式说明行：聊天区顶部一行 13 号三级色。
class _DirectionNotice extends StatelessWidget {
  const _DirectionNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(AppSpacing.page, 8, AppSpacing.page, 0),
      color: AppColors.bg,
      child: Text('正在聊方向，回答可转成计划', style: AppTextStyles.auxiliaryTertiary),
    );
  }
}

/// DESIGN.md 6.13 空状态：IP 120 + 标题 + 说明；
/// 6.17 空态方向胶囊只在普通答疑无消息时出现（SPEC M9 2.1）。
class _QaEmptyState extends StatelessWidget {
  const _QaEmptyState({
    required this.showDirectionEntry,
    required this.onDirection,
  });

  final bool showDirectionEntry;
  final VoidCallback onDirection;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 40, left: 32, right: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const AppIpImage(variant: AppIpVariant.shoulder, size: 120),
            const SizedBox(height: 16),
            const Text('有什么不会的，直接问我', style: AppTextStyles.bodyMedium),
            const SizedBox(height: 8),
            const Text('文字、拍照都可以', style: AppTextStyles.auxiliaryTertiary),
            if (showDirectionEntry) ...<Widget>[
              const SizedBox(height: 24),
              Semantics(
                button: true,
                child: GestureDetector(
                  key: const ValueKey<String>('qa-direction-entry'),
                  behavior: HitTestBehavior.opaque,
                  onTap: onDirection,
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.bg,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.divider),
                    ),
                    child: Text(
                      '不确定学什么方向？聊聊',
                      style: AppTextStyles.auxiliary.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
