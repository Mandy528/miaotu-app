import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../../core/ui/app_motion.dart';
import '../../../../core/ui/app_queued_bubble.dart';
import '../../../../core/ui/app_text_button.dart';
import '../../../../core/ui/design_tokens.dart';

/// DESIGN.md 6.17 使用者消息：靠右、最大宽 80%、内边距 12×14、
/// 圆角「右上 16 / 右下 4」、底色 primary-soft。
class QaUserTextBubble extends StatelessWidget {
  const QaUserTextBubble({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.8,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.primarySoft,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(AppRadius.bubble),
            topRight: Radius.circular(AppRadius.bubble),
            bottomRight: Radius.circular(AppRadius.bubbleTail),
            bottomLeft: Radius.circular(AppRadius.bubble),
          ),
        ),
        child: Text(text, style: AppTextStyles.body),
      ),
    );
  }
}

/// DESIGN.md 6.17 图片消息：120×120 缩略图、圆角 12，靠右展示。
class QaUserImageBubble extends StatelessWidget {
  const QaUserImageBubble({
    super.key,
    required this.imageKey,
    required this.bytes,
  });

  final String imageKey;
  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Image.memory(
          bytes,
          key: ValueKey<String>(imageKey),
          width: AppInputBar.thumbnailSize,
          height: AppInputBar.thumbnailSize,
          fit: BoxFit.cover,
          gaplessPlayback: true,
        ),
      ),
    );
  }
}

/// DESIGN.md 6.17 正在解答：白色小气泡 + 三点脉动（1.2 s，依次错开 0.2 s）
/// + 右侧 13 号「正在解答」；系统减少动态时改为静止。
class QaPendingBubble extends StatefulWidget {
  const QaPendingBubble({super.key});

  @override
  State<QaPendingBubble> createState() => _QaPendingBubbleState();
}

class _QaPendingBubbleState extends State<QaPendingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.typingLoop,
  );
  bool _running = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool reduceMotion = AppMotion.reduce(context);
    if (reduceMotion) {
      if (_running) {
        _controller.stop();
        _controller.value = 0;
        _running = false;
      }
    } else if (!_running) {
      _controller.repeat();
      _running = true;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 单点透明度曲线：0% 起亮、40% 最亮、80% 与 100% 最暗（对应原型 keyframes）。
  double _opacityAt(double phase) {
    final double local = (phase % 1 + 1) % 1;
    if (local <= 0.4) {
      return 0.25 + 0.75 * (local / 0.4);
    }
    if (local >= 0.8) {
      return 0.25;
    }
    return 1 - 0.75 * ((local - 0.4) / 0.4);
  }

  @override
  Widget build(BuildContext context) {
    final bool reduceMotion = AppMotion.reduce(context);

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.card),
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(AppRadius.bubble),
            topRight: Radius.circular(AppRadius.bubble),
            bottomRight: Radius.circular(AppRadius.bubble),
            bottomLeft: Radius.circular(AppRadius.bubbleTail),
          ),
          boxShadow: AppShadows.card,
        ),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (BuildContext context, Widget? child) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (int index = 0; index < 3; index++) ...<Widget>[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.primaryDeep.withValues(
                        alpha: reduceMotion
                            ? 0.6
                            : _opacityAt(_controller.value - index * 0.2),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Text('正在解答', style: AppTextStyles.auxiliaryTertiary),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// DESIGN.md 6.17 排队气泡：断网时该条提问已入队，联网后原位替换为回答。
class QaQueuedBubble extends StatelessWidget {
  const QaQueuedBubble({super.key});

  @override
  Widget build(BuildContext context) {
    return const Align(
      alignment: Alignment.centerLeft,
      child: AppQueuedBubble(),
    );
  }
}

/// 失败回答：一行原因 + 可选「去配置 / 去换模型」+ 「重试」，
/// 重试复用原请求与上下文，不重复追加提问（SPEC M11 2.6）。
class QaErrorBubble extends StatelessWidget {
  const QaErrorBubble({
    super.key,
    required this.reason,
    required this.onRetry,
    this.actionLabel,
    this.onAction,
    this.showRetry = true,
  });

  final String reason;
  final VoidCallback onRetry;

  /// 「去配置」或「去换模型」；为 null 时只显示重试。
  final String? actionLabel;
  final VoidCallback? onAction;

  /// 模型名不存在属于确定性失败，只给配置入口，不给重试。
  final bool showRetry;

  @override
  Widget build(BuildContext context) {
    final String? label = actionLabel;
    final VoidCallback? action = onAction;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.card),
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(AppRadius.bubble),
            topRight: Radius.circular(AppRadius.bubble),
            bottomRight: Radius.circular(AppRadius.bubble),
            bottomLeft: Radius.circular(AppRadius.bubbleTail),
          ),
          boxShadow: AppShadows.card,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              reason,
              style: AppTextStyles.body.copyWith(color: AppColors.error),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (label != null && action != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: AppTextButton(label: label, onPressed: action),
                  ),
                if (showRetry) AppTextButton(label: '重试', onPressed: onRetry),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
