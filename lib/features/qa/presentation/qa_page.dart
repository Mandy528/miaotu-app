import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/media/question_image_picker.dart';
import '../../../core/ui/app_ip_image.dart';
import '../../../core/ui/app_toast.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../../profile/application/ai_config_focus.dart';
import '../../wrong_book/application/wrong_book_controller.dart';
import '../../wrong_book/domain/wrong_question.dart';
import '../application/qa_controller.dart';
import '../domain/qa_message.dart';
import 'widgets/category_sheet.dart';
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
      case QaSendResult.needsAiConfig:
        _input.text = text;
        setState(() {});
        guideToAiConfig(context, ref);
        return;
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
    if (result == QaSendResult.needsAiConfig) {
      guideToAiConfig(context, ref);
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

  @override
  Widget build(BuildContext context) {
    final QaState state = ref.watch(qaControllerProvider);
    final bool canSend = _input.text.trim().isNotEmpty && !state.answering;

    return SafeArea(
      bottom: false,
      child: Column(
        children: <Widget>[
          const AppTopNav(title: '答疑'),
          Expanded(
            child: state.isEmpty
                ? const _QaEmptyState()
                : ColoredBox(
                    color: AppColors.bgGroup,
                    child: ListView.separated(
                      controller: _scroll,
                      padding: const EdgeInsets.all(AppSpacing.page),
                      itemCount: state.messages.length,
                      separatorBuilder: (BuildContext context, int index) =>
                          const SizedBox(height: 12),
                      itemBuilder: (BuildContext context, int index) {
                        return _buildMessage(state.messages[index]);
                      },
                    ),
                  ),
          ),
          QaInputBar(
            controller: _input,
            canSend: canSend,
            onSend: _send,
            onPickCamera: () => _pick(QuestionImageSource.camera),
            onPickAlbum: () => _pick(QuestionImageSource.album),
          ),
        ],
      ),
    );
  }

  Widget _buildMessage(QaMessage message) {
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
      case QaErrorMessage(:final String reason):
        return QaErrorBubble(
          reason: reason,
          onRetry: () => ref.read(qaControllerProvider.notifier).retry(),
        );
    }
  }
}

/// DESIGN.md 6.13 空状态：IP 120 + 标题 + 说明。
class _QaEmptyState extends StatelessWidget {
  const _QaEmptyState();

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
          ],
        ),
      ),
    );
  }
}
