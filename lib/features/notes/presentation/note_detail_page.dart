import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/ai_models.dart';
import '../../../core/ui/app_card.dart';
import '../../../core/ui/app_primary_button.dart';
import '../../../core/ui/app_text_field.dart';
import '../../../core/ui/app_toast.dart';
import '../../../core/ui/app_top_nav.dart';
import '../../../core/ui/design_tokens.dart';
import '../application/notes_controller.dart';
import 'widgets/note_sheets.dart';

/// P-15 笔记详情（SPEC M8 2.3）：标题与要点只改本地草稿，点「保存」才落库。
class NoteDetailPage extends ConsumerStatefulWidget {
  const NoteDetailPage({super.key});

  @override
  ConsumerState<NoteDetailPage> createState() => _NoteDetailPageState();
}

class _NoteDetailPageState extends ConsumerState<NoteDetailPage> {
  late final TextEditingController _title;
  late final List<List<TextEditingController>> _points;

  /// 保存 / 删除后主动离开：跳过「放弃本次修改？」的拦截。
  bool _allowPop = false;

  @override
  void initState() {
    super.initState();
    final NoteEditorState? editor = ref.read(noteEditorControllerProvider);
    _title = TextEditingController(text: editor?.title ?? '');
    _points = <List<TextEditingController>>[
      for (final NoteSection section
          in editor?.sections ?? const <NoteSection>[])
        <TextEditingController>[
          for (final String point in section.points)
            TextEditingController(text: point),
        ],
    ];
  }

  @override
  void dispose() {
    _title.dispose();
    for (final List<TextEditingController> section in _points) {
      for (final TextEditingController point in section) {
        point.dispose();
      }
    }
    super.dispose();
  }

  /// 有改动或未入库的新草稿都先问一次；放弃则清空草稿再离开（SPEC M8 2.3）。
  Future<bool> _confirmLeave() async {
    final NoteEditorState? editor = ref.read(noteEditorControllerProvider);
    if (editor == null || !editor.needsDiscardConfirm) {
      return true;
    }
    final bool discard = await showNoteDiscardSheet(context);
    if (!mounted || !discard) {
      return false;
    }
    ref.read(noteEditorControllerProvider.notifier).clear();
    return true;
  }

  Future<void> _leave() async {
    if (_allowPop) {
      _pop();
      return;
    }
    if (await _confirmLeave()) {
      _pop();
    }
  }

  void _pop() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/notes');
    }
  }

  Future<void> _save() async {
    final NoteEditorState? editor = ref.read(noteEditorControllerProvider);
    if (editor == null) {
      return;
    }
    if (editor.title.trim().isEmpty) {
      ref.read(toastControllerProvider.notifier).show('标题不能为空');
      return;
    }
    final bool saved = await ref
        .read(noteEditorControllerProvider.notifier)
        .save();
    if (!mounted) {
      return;
    }
    if (!saved) {
      ref.read(toastControllerProvider.notifier).show(NoteCopy.saveFailed);
      return;
    }
    ref.read(noteEditorControllerProvider.notifier).clear();
    ref.read(toastControllerProvider.notifier).show('已保存');
    _allowPop = true;
    _pop();
  }

  Future<void> _delete() async {
    final bool confirmed = await showNoteDeleteSheet(context);
    if (!confirmed || !mounted) {
      return;
    }
    final bool deleted = await ref
        .read(noteEditorControllerProvider.notifier)
        .deleteCurrent();
    if (!mounted) {
      return;
    }
    if (!deleted) {
      ref.read(toastControllerProvider.notifier).show(NoteCopy.deleteFailed);
      return;
    }
    ref.read(noteEditorControllerProvider.notifier).clear();
    ref.read(toastControllerProvider.notifier).show('已删除');
    _allowPop = true;
    _pop();
  }

  @override
  Widget build(BuildContext context) {
    final NoteEditorState? editor = ref.watch(noteEditorControllerProvider);

    return PopScope<void>(
      canPop: _allowPop,
      onPopInvokedWithResult: (bool didPop, void result) {
        if (didPop) {
          return;
        }
        Future<void>.microtask(_leave);
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          bottom: false,
          child: editor == null
              ? Column(
                  children: <Widget>[
                    AppTopNav(title: '笔记详情', onBack: _pop),
                    const Expanded(
                      child: Center(
                        child: Text(
                          '这篇笔记已不存在',
                          style: AppTextStyles.auxiliaryTertiary,
                        ),
                      ),
                    ),
                  ],
                )
              : Column(
                  children: <Widget>[
                    AppTopNav(
                      title: '笔记详情',
                      onBack: _leave,
                      trailing: _DeleteAction(onTap: _delete),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.page,
                          8,
                          AppSpacing.page,
                          24,
                        ),
                        children: <Widget>[
                          AppTextField(
                            key: const ValueKey<String>('note-detail-title'),
                            label: '标题',
                            hint: '笔记标题',
                            controller: _title,
                            maxLength: 60,
                            onChanged: (String value) => ref
                                .read(noteEditorControllerProvider.notifier)
                                .updateTitle(value),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _metaLabel(editor),
                            style: AppTextStyles.auxiliaryTertiary,
                          ),
                          const SizedBox(height: AppSpacing.section),
                          for (int section = 0;
                              section < editor.sections.length;
                              section++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _SectionCard(
                                section: editor.sections[section],
                                sectionIndex: section,
                                controllers: _points[section],
                                onPointChanged: (int point, String value) => ref
                                    .read(
                                      noteEditorControllerProvider.notifier,
                                    )
                                    .updatePoint(
                                      sectionIndex: section,
                                      pointIndex: point,
                                      value: value,
                                    ),
                              ),
                            ),
                          if (editor.keywords.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 12),
                            _KeywordCard(keywords: editor.keywords),
                          ],
                        ],
                      ),
                    ),
                    _SaveBar(onSave: _save),
                  ],
                ),
        ),
      ),
    );
  }

  /// 来源与最近保存日期：与列表卡的元信息同一口径。
  String _metaLabel(NoteEditorState editor) {
    final DateTime date = DateTime.fromMillisecondsSinceEpoch(
      editor.createdAt,
    );
    return '${editor.source.label} · ${date.month}月${date.day}日';
  }
}

/// 右上「删除」：危险操作文字用 error 色区分（DESIGN.md 6.19）。
class _DeleteAction extends StatelessWidget {
  const _DeleteAction({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        key: const ValueKey<String>('note-delete'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            '删除',
            style: AppTextStyles.bodyMedium.copyWith(color: AppColors.error),
          ),
        ),
      ),
    );
  }
}

/// 分节卡片：小节标题 17/500 + 要点列表，每个要点都可直接编辑。
class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.section,
    required this.sectionIndex,
    required this.controllers,
    required this.onPointChanged,
  });

  final NoteSection section;
  final int sectionIndex;
  final List<TextEditingController> controllers;
  final void Function(int pointIndex, String value) onPointChanged;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(section.heading, style: AppTextStyles.navEmphasis),
          const SizedBox(height: 12),
          for (int point = 0; point < controllers.length; point++)
            Padding(
              padding: EdgeInsets.only(
                bottom: point == controllers.length - 1 ? 0 : 12,
              ),
              child: AppTextField(
                key: ValueKey<String>('note-point-$sectionIndex-$point'),
                label: '要点 ${point + 1}',
                hint: '输入要点',
                controller: controllers[point],
                onChanged: (String value) => onPointChanged(point, value),
              ),
            ),
        ],
      ),
    );
  }
}

/// 关键词行：本版本只展示，不单独编辑（SPEC M8 2.3）。
class _KeywordCard extends StatelessWidget {
  const _KeywordCard({required this.keywords});

  final List<String> keywords;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text('关键词', style: AppTextStyles.auxiliary),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final String keyword in keywords)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(AppRadius.tag),
                  ),
                  child: Text(
                    keyword,
                    style: AppTextStyles.auxiliary.copyWith(
                      color: AppColors.primaryDeep,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 底部固定「保存」：每页唯一主按钮。
class _SaveBar extends StatelessWidget {
  const _SaveBar({required this.onSave});

  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.page,
        12,
        AppSpacing.page,
        AppSpacing.page + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: const BoxDecoration(
        color: AppColors.bg,
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: AppPrimaryButton(
        key: const ValueKey<String>('note-save'),
        label: '保存',
        expand: true,
        onPressed: onSave,
      ),
    );
  }
}
