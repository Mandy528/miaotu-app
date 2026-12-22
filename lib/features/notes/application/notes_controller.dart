import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/media/temp_image_store.dart';
import '../../../core/network/ai_client.dart';
import '../../../core/network/ai_models.dart';
import '../data/note_repository.dart';
import '../domain/note.dart';

final Provider<NoteRepository> noteRepositoryProvider =
    Provider<NoteRepository>((Ref ref) {
      return NoteRepository(ref.watch(appDependenciesProvider).database);
    });

/// 列表数据：每次进入或写入后重新读库，按更新时间倒序（SPEC M8 2.4）。
final notesListProvider = FutureProvider.autoDispose<List<Note>>((Ref ref) {
  return ref.watch(noteRepositoryProvider).loadAll();
});

/// 「我的」页的数量：与列表读同一事实，写入后一起失效。
final noteCountProvider = FutureProvider.autoDispose<int>((Ref ref) {
  return ref.watch(noteRepositoryProvider).count();
});

void refreshNotes(Ref ref) {
  ref.invalidate(notesListProvider);
  ref.invalidate(noteCountProvider);
}

/// 失败文案：页面只展示这里的文字（SPEC M8 2.2）。
abstract final class NoteCopy {
  static const String generateFailed = '笔记整理失败，请重试';
  static const String saveFailed = '保存失败，请重试';
  static const String deleteFailed = '删除失败，请重试';
  static const String emptyInput = '还没有可整理的内容';
}

/// 一次整理会话的阶段：列表页据此显示加载 / 失败与重试。
enum NoteGenerateStage { idle, generating, failed }

@immutable
class NoteGenerateState {
  const NoteGenerateState({
    this.stage = NoteGenerateStage.idle,
    this.failureReason,
    this.source = NoteSource.text,
    this.pendingText = '',
    this.pendingImageBytes,
    this.pendingImagePath,
  });

  final NoteGenerateStage stage;
  final String? failureReason;

  /// 本次资料的来源类型：图片结束即失效，但来源要记进入库数据。
  final NoteSource source;

  /// 失败后重试复用的原资料：文字或图片，都不要求用户重新拍（SPEC M8 2.3）。
  final String pendingText;
  final Uint8List? pendingImageBytes;

  /// 本次识别用的临时图片路径，会话结束时删除（SPEC M8 2.2）。
  final String? pendingImagePath;

  bool get generating => stage == NoteGenerateStage.generating;

  bool get failed => stage == NoteGenerateStage.failed;
}

class NoteGenerateController extends Notifier<NoteGenerateState> {
  late AiClient _aiClient;
  late TempImageStore _tempImageStore;
  bool _disposed = false;

  @override
  NoteGenerateState build() {
    _aiClient = ref.watch(aiClientProvider);
    _tempImageStore = ref.watch(appDependenciesProvider).tempImageStore;
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    return const NoteGenerateState();
  }

  /// 粘贴文字：纯文字请求，不产生临时文件。
  Future<bool> generateFromText(String text) async {
    final String trimmed = text.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    return _run(source: NoteSource.text, text: trimmed);
  }

  /// 拍照 / 相册：先把图片落到临时文件，结束后删除；库里不存图片路径。
  Future<bool> generateFromImage({
    required NoteSource source,
    required Uint8List bytes,
  }) async {
    await cancel();
    final String path = await _tempImageStore.save(bytes);
    if (_disposed) {
      await _tempImageStore.delete(path);
      return false;
    }
    return _run(
      source: source,
      text: '',
      imageBytes: bytes,
      imagePath: path,
    );
  }

  /// 重试：原样复用上一次的资料，不重新选图、不重新粘贴。
  Future<bool> retry() async {
    final NoteGenerateState current = state;
    if (current.stage == NoteGenerateStage.generating) {
      return false;
    }
    return _run(
      source: current.source,
      text: current.pendingText,
      imageBytes: current.pendingImageBytes,
      imagePath: current.pendingImagePath,
    );
  }

  /// 结束会话：删除临时图片并回到空闲；生成成功时同样走这里。
  Future<void> cancel() async {
    final String? path = state.pendingImagePath;
    state = const NoteGenerateState();
    if (path != null) {
      await _tempImageStore.delete(path);
    }
  }

  Future<bool> _run({
    required NoteSource source,
    required String text,
    Uint8List? imageBytes,
    String? imagePath,
  }) async {
    state = NoteGenerateState(
      stage: NoteGenerateStage.generating,
      source: source,
      pendingText: text,
      pendingImageBytes: imageBytes,
      pendingImagePath: imagePath,
    );
    try {
      final NoteDraft draft = await _aiClient.generateNote(
        NoteRequestInput(text: text, imageBytes: imageBytes),
      );
      if (_disposed) {
        return false;
      }
      await _deleteImage(imagePath);
      if (_disposed) {
        return false;
      }
      ref
          .read(noteEditorControllerProvider.notifier)
          .startNew(draft: draft, source: source);
      state = const NoteGenerateState();
      return true;
    } catch (_) {
      if (_disposed) {
        return false;
      }
      state = NoteGenerateState(
        stage: NoteGenerateStage.failed,
        failureReason: NoteCopy.generateFailed,
        source: source,
        pendingText: text,
        pendingImageBytes: imageBytes,
        pendingImagePath: imagePath,
      );
      return false;
    }
  }

  Future<void> _deleteImage(String? path) async {
    if (path == null) {
      return;
    }
    await _tempImageStore.delete(path);
  }
}

final NotifierProvider<NoteGenerateController, NoteGenerateState>
noteGenerateControllerProvider =
    NotifierProvider<NoteGenerateController, NoteGenerateState>(
      NoteGenerateController.new,
    );

/// 详情页的本地草稿：生成结果与已入库笔记共用同一份可编辑状态。
/// 只有点「保存」才写库（SPEC M8 2.3）。
@immutable
class NoteEditorState {
  const NoteEditorState({
    required this.id,
    required this.title,
    required this.sections,
    required this.keywords,
    required this.source,
    required this.createdAt,
    required this.isNew,
    this.dirty = false,
    this.saving = false,
  });

  final int? id;
  final String title;
  final List<NoteSection> sections;
  final List<String> keywords;
  final NoteSource source;
  final int createdAt;
  final bool isNew;
  final bool dirty;
  final bool saving;

  /// 返回时是否需要提示放弃：未入库的新草稿，或已有改动（SPEC M8 2.3）。
  bool get needsDiscardConfirm => isNew || dirty;

  NoteEditorState copyWith({
    int? id,
    String? title,
    List<NoteSection>? sections,
    bool? dirty,
    bool? saving,
  }) {
    return NoteEditorState(
      id: id ?? this.id,
      title: title ?? this.title,
      sections: sections ?? this.sections,
      keywords: keywords,
      source: source,
      createdAt: createdAt,
      isNew: isNew,
      dirty: dirty ?? this.dirty,
      saving: saving ?? this.saving,
    );
  }
}

class NoteEditorController extends Notifier<NoteEditorState?> {
  late NoteRepository _repository;
  bool _disposed = false;

  @override
  NoteEditorState? build() {
    _repository = ref.watch(noteRepositoryProvider);
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    return null;
  }

  /// 生成成功：进入详情编辑，未保存前不入库。
  void startNew({required NoteDraft draft, required NoteSource source}) {
    state = NoteEditorState(
      id: null,
      title: draft.title,
      sections: draft.sections,
      keywords: draft.keywords,
      source: source,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      isNew: true,
    );
  }

  /// 打开已入库的笔记：编辑只作用于这份本地草稿。
  void startExisting(Note note) {
    state = NoteEditorState(
      id: note.id,
      title: note.title,
      sections: note.sections,
      keywords: note.keywords,
      source: note.source,
      createdAt: note.createdAt,
      isNew: false,
    );
  }

  void updateTitle(String value) {
    final NoteEditorState? current = state;
    if (current == null || current.title == value) {
      return;
    }
    state = current.copyWith(title: value, dirty: true);
  }

  void updatePoint({
    required int sectionIndex,
    required int pointIndex,
    required String value,
  }) {
    final NoteEditorState? current = state;
    if (current == null ||
        sectionIndex >= current.sections.length ||
        pointIndex >= current.sections[sectionIndex].points.length) {
      return;
    }
    final List<NoteSection> sections = <NoteSection>[...current.sections];
    final NoteSection section = sections[sectionIndex];
    final List<String> points = <String>[...section.points];
    if (points[pointIndex] == value) {
      return;
    }
    points[pointIndex] = value;
    sections[sectionIndex] = NoteSection(heading: section.heading, points: points);
    state = current.copyWith(sections: sections, dirty: true);
  }

  /// 保存：新草稿插入，已有笔记覆盖；成功后回到列表并刷新数量。
  Future<bool> save() async {
    final NoteEditorState? current = state;
    if (current == null || current.saving) {
      return false;
    }
    final String title = current.title.trim();
    if (title.isEmpty) {
      return false;
    }
    state = current.copyWith(saving: true);
    final int now = DateTime.now().millisecondsSinceEpoch;
    try {
      final int? id = current.id;
      if (id == null) {
        final int inserted = await _repository.insert(
          title: title,
          sections: current.sections,
          keywords: current.keywords,
          source: current.source,
          now: now,
        );
        if (_disposed) {
          return false;
        }
        state = current.copyWith(
          id: inserted,
          title: title,
          dirty: false,
          saving: false,
        );
      } else {
        await _repository.update(
          id: id,
          title: title,
          sections: current.sections,
          keywords: current.keywords,
          now: now,
        );
        if (_disposed) {
          return false;
        }
        state = current.copyWith(title: title, dirty: false, saving: false);
      }
      refreshNotes(ref);
      return true;
    } catch (_) {
      if (!_disposed) {
        state = current.copyWith(saving: false);
      }
      return false;
    }
  }

  /// 删除当前笔记：确认后调用，只删这一条。
  Future<bool> deleteCurrent() async {
    final int? id = state?.id;
    if (id == null) {
      return false;
    }
    try {
      final bool deleted = await _repository.delete(id);
      if (!deleted) {
        return false;
      }
      refreshNotes(ref);
      state = null;
      return true;
    } catch (_) {
      return false;
    }
  }

  void clear() {
    state = null;
  }
}

final NotifierProvider<NoteEditorController, NoteEditorState?>
noteEditorControllerProvider =
    NotifierProvider<NoteEditorController, NoteEditorState?>(
      NoteEditorController.new,
    );
