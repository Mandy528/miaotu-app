import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/providers.dart';
import '../../../core/media/question_image_picker.dart';
import '../../../core/ui/app_action_bar.dart';
import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_ip_image.dart';
import '../../../core/ui/app_motion.dart';
import '../../../core/ui/app_primary_button.dart';
import '../../../core/ui/app_text_button.dart';
import '../../../core/ui/app_text_field.dart';
import '../../../core/ui/app_toast.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../application/notes_controller.dart';
import '../domain/note.dart';
import 'widgets/note_sheets.dart';

/// P-14 复习笔记列表（SPEC M8 2.1 / 2.4）：顶部搜索 → 笔记卡 → 右上「导入」。
/// SPEC M10 2.2：点击看详情，长按进入选中态并从底部浮起操作条。
class NotesPage extends ConsumerStatefulWidget {
  const NotesPage({super.key});

  @override
  ConsumerState<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends ConsumerState<NotesPage> {
  final TextEditingController _search = TextEditingController();

  /// 长按选中的笔记：只有一条，× 或滑动列表即取消（SPEC M10 2.2）。
  Note? _selected;

  @override
  void initState() {
    super.initState();
    _search.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _search.removeListener(_onSearchChanged);
    _search.dispose();
    super.dispose();
  }

  void _onSearchChanged() => setState(() {});

  /// 返回「我的」：先把生成会话收尾，临时图片不会留下（SPEC M8 2.2）。
  Future<void> _back() async {
    await ref.read(noteGenerateControllerProvider.notifier).cancel();
    if (!mounted) {
      return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/profile');
    }
  }

  Future<void> _openImport() async {
    final NoteImportAction? action = await showNoteImportSheet(context);
    if (action == null || !mounted) {
      return;
    }
    switch (action) {
      case NoteImportAction.camera:
      case NoteImportAction.album:
        final QuestionImageSource source = action == NoteImportAction.camera
            ? QuestionImageSource.camera
            : QuestionImageSource.album;
        final PickedQuestionImage? picked = await ref
            .read(appDependenciesProvider)
            .imagePicker
            .pick(source);
        if (picked == null || !mounted) {
          return;
        }
        await _generateImage(
          source == QuestionImageSource.camera
              ? NoteSource.photo
              : NoteSource.album,
          picked.bytes,
        );
        return;
      case NoteImportAction.text:
        final String? text = await showNoteTextSheet(context);
        if (text == null || !mounted) {
          return;
        }
        await _generateText(text);
        return;
    }
  }

  Future<void> _generateImage(NoteSource source, Uint8List bytes) async {
    final bool ok = await ref
        .read(noteGenerateControllerProvider.notifier)
        .generateFromImage(source: source, bytes: bytes);
    _afterGenerate(ok);
  }

  Future<void> _generateText(String text) async {
    final bool ok = await ref
        .read(noteGenerateControllerProvider.notifier)
        .generateFromText(text);
    _afterGenerate(ok);
  }

  Future<void> _retry() async {
    final bool ok = await ref
        .read(noteGenerateControllerProvider.notifier)
        .retry();
    _afterGenerate(ok);
  }

  /// 生成成功即进入详情编辑；失败留在列表页显示原因与「重试」（SPEC M8 2.2）。
  void _afterGenerate(bool ok) {
    if (!mounted || !ok) {
      return;
    }
    context.push('/notes/detail');
  }

  void _openNote(Note note) {
    setState(() => _selected = null);
    ref.read(noteEditorControllerProvider.notifier).startExisting(note);
    context.push('/notes/detail');
  }

  /// 长按进入选中态：只允许单选，切换条目时直接替换（SPEC M10 2.2）。
  void _select(Note note) {
    setState(() => _selected = note);
  }

  void _clearSelection() {
    if (_selected != null) {
      setState(() => _selected = null);
    }
  }

  /// 删除走二次确认，确认后条目消失并刷新「我的」页数量。
  Future<void> _deleteSelected() async {
    final Note? note = _selected;
    if (note == null) {
      return;
    }
    final bool confirmed = await showNoteDeleteSheet(context);
    if (!confirmed || !mounted) {
      return;
    }
    final NoteEditorController editor = ref.read(
      noteEditorControllerProvider.notifier,
    );
    editor.startExisting(note);
    final bool deleted = await editor.deleteCurrent();
    if (!mounted) {
      return;
    }
    setState(() => _selected = null);
    ref
        .read(toastControllerProvider.notifier)
        .show(deleted ? '已删除' : NoteCopy.deleteFailed);
  }

  @override
  Widget build(BuildContext context) {
    final NoteGenerateState generation = ref.watch(
      noteGenerateControllerProvider,
    );

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            AppTopNav(
              title: '复习笔记',
              onBack: _back,
              trailing: AppTextButton(
                key: const ValueKey<String>('note-import'),
                label: '导入',
                onPressed: _openImport,
              ),
            ),
            Expanded(
              child: Stack(
                children: <Widget>[
                  generation.generating
                      ? const _NoteGeneratingView()
                      : generation.failed
                      ? _NoteGenerateFailure(
                          reason:
                              generation.failureReason ?? NoteCopy.generateFailed,
                          onRetry: _retry,
                        )
                      : _NotesBody(
                          search: _search,
                          onImport: _openImport,
                          onOpenNote: _openNote,
                          onLongPressNote: _select,
                          onScroll: _clearSelection,
                          selectedId: _selected?.id,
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
                            id: 'edit',
                            label: '编辑',
                            onTap: () => _openNote(_selected!),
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
          ],
        ),
      ),
    );
  }
}

class _NotesBody extends ConsumerWidget {
  const _NotesBody({
    required this.search,
    required this.onImport,
    required this.onOpenNote,
    required this.onLongPressNote,
    required this.onScroll,
    required this.selectedId,
  });

  final TextEditingController search;
  final VoidCallback onImport;
  final ValueChanged<Note> onOpenNote;
  final ValueChanged<Note> onLongPressNote;
  final VoidCallback onScroll;
  final int? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Note>> notes = ref.watch(notesListProvider);
    final String query = search.text;

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            8,
            AppSpacing.page,
            8,
          ),
          child: AppTextField(
            key: const ValueKey<String>('note-search'),
            label: '搜索',
            hint: '标题、要点或关键词',
            controller: search,
          ),
        ),
        Expanded(
          child: notes.when(
            loading: () => const SizedBox.shrink(),
            error: (Object error, StackTrace stack) => _NoteDataFailed(
              onRetry: () => ref.invalidate(notesListProvider),
            ),
            data: (List<Note> all) {
              if (all.isEmpty) {
                return _NotesEmpty(onImport: onImport);
              }
              final List<Note> filtered = searchNotes(all, query);
              if (filtered.isEmpty) {
                return const Center(
                  child: Text(
                    '没有找到相关笔记',
                    style: AppTextStyles.auxiliaryTertiary,
                  ),
                );
              }
              return NotificationListener<ScrollStartNotification>(
                onNotification: (ScrollStartNotification notification) {
                  onScroll();
                  return false;
                },
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    8,
                    AppSpacing.page,
                    104,
                  ),
                  itemCount: filtered.length,
                  separatorBuilder: (BuildContext context, int index) =>
                      const SizedBox(height: 12),
                  itemBuilder: (BuildContext context, int index) {
                    final Note note = filtered[index];
                    return AppStaggeredEntrance(
                      index: index,
                      child: _NoteCard(
                        key: ValueKey<String>('note-card-${note.id}'),
                        note: note,
                        selected: note.id == selectedId,
                        onTap: () => onOpenNote(note),
                        onLongPress: () => onLongPressNote(note),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// P-14 笔记卡：标题 17/500、摘要两行、来源 · 日期 13、右侧箭头。
class _NoteCard extends StatelessWidget {
  const _NoteCard({
    super.key,
    required this.note,
    required this.onTap,
    required this.onLongPress,
    this.selected = false,
  });

  final Note note;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPress,
        child: AppCard(
          selected: selected,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      note.title,
                      style: AppTextStyles.navEmphasis,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      note.summary,
                      style: AppTextStyles.body.copyWith(
                        color: AppColors.textSecondary,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      note.metaLabel,
                      style: AppTextStyles.auxiliaryTertiary,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Icon(
                  LucideIcons.chevronRight,
                  size: 16,
                  color: AppColors.textTertiary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// DESIGN.md 6.13 空状态：还没有任何笔记。
class _NotesEmpty extends StatelessWidget {
  const _NotesEmpty({required this.onImport});

  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        8,
        AppSpacing.page,
        AppSpacing.page,
      ),
      children: <Widget>[
        AppCard(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.card,
            vertical: 32,
          ),
          child: Column(
            children: <Widget>[
              const AppIpImage(variant: AppIpVariant.shoulder, size: 120),
              const SizedBox(height: AppSpacing.page),
              const Text('还没有笔记', style: AppTextStyles.bodyMedium),
              const SizedBox(height: 8),
              const Text(
                '拍一张或粘贴一段文字，让 AI 整理成笔记',
                textAlign: TextAlign.center,
                style: AppTextStyles.auxiliaryTertiary,
              ),
              const SizedBox(height: 24),
              AppPrimaryButton(
                key: const ValueKey<String>('note-empty-import'),
                label: '导入',
                onPressed: onImport,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// DESIGN.md 6.14：居中圆环 + 「正在整理笔记」。
class _NoteGeneratingView extends StatelessWidget {
  const _NoteGeneratingView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(
              width: 48,
              height: 48,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: AppColors.primary,
                backgroundColor: AppColors.divider,
              ),
            ),
            const SizedBox(height: 24),
            const Text('正在整理笔记', style: AppTextStyles.bodyMedium),
            const SizedBox(height: 8),
            Text(
              '识别资料并整理成分节笔记',
              style: AppTextStyles.auxiliaryTertiary,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// 失败：同一位置显示原因与「重试」，重试复用原资料。
class _NoteGenerateFailure extends StatelessWidget {
  const _NoteGenerateFailure({required this.reason, required this.onRetry});

  final String reason;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              reason,
              style: AppTextStyles.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              '用同一份资料再整理一次',
              style: AppTextStyles.auxiliaryTertiary,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            AppTextButton(
              key: const ValueKey<String>('note-generate-retry'),
              label: '重试',
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }
}

/// 数据库打不开（含迁移失败）：明确报错并允许重试，不静默当成空列表。
class _NoteDataFailed extends StatelessWidget {
  const _NoteDataFailed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        8,
        AppSpacing.page,
        AppSpacing.page,
      ),
      children: <Widget>[
        AppCard(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.card,
            vertical: 32,
          ),
          child: Column(
            children: <Widget>[
              const Text('数据初始化失败', style: AppTextStyles.bodyMedium),
              const SizedBox(height: 8),
              const Text(
                '笔记数据无法打开，请重启应用后重试。',
                textAlign: TextAlign.center,
                style: AppTextStyles.auxiliaryTertiary,
              ),
              const SizedBox(height: 24),
              AppPrimaryButton(label: '重试', onPressed: onRetry),
            ],
          ),
        ),
      ],
    );
  }
}
