import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/wrong_book_repository.dart';
import '../domain/wrong_question.dart';
import 'wrong_book_controller.dart';

/// 一次复习会话的状态：题目快照 + 当前题号 + 自评计数。
/// 掌握状态本身不在这里，写库后统一由 wrong_book_controller 刷新相关页面。
@immutable
class ReviewState {
  const ReviewState({
    this.loading = true,
    this.failed = false,
    this.questions = const <WrongQuestion>[],
    this.index = 0,
    this.revealed = false,
    this.remembered = 0,
    this.forgotten = 0,
    this.saving = false,
  });

  final bool loading;

  /// 读取复习范围失败：页面给出重试入口，不静默当成「没有题目」。
  final bool failed;
  final List<WrongQuestion> questions;
  final int index;
  final bool revealed;
  final int remembered;
  final int forgotten;
  final bool saving;

  int get total => questions.length;

  /// 最后一题评价后进入完成页（SPEC M6 2.3）。
  bool get finished => !loading && !failed && index >= questions.length;

  WrongQuestion? get current =>
      index < questions.length ? questions[index] : null;

  ReviewState copyWith({
    bool? loading,
    bool? failed,
    List<WrongQuestion>? questions,
    int? index,
    bool? revealed,
    int? remembered,
    int? forgotten,
    bool? saving,
  }) {
    return ReviewState(
      loading: loading ?? this.loading,
      failed: failed ?? this.failed,
      questions: questions ?? this.questions,
      index: index ?? this.index,
      revealed: revealed ?? this.revealed,
      remembered: remembered ?? this.remembered,
      forgotten: forgotten ?? this.forgotten,
      saving: saving ?? this.saving,
    );
  }
}

/// 复习范围只取当前分类未掌握题、按收录时间升序（SPEC M6 2.2），
/// 所以进入时读一次快照，会话内顺序稳定。
class ReviewController extends Notifier<ReviewState> {
  late WrongBookRepository _repository;
  int _categoryId = 0;
  bool _disposed = false;

  @override
  ReviewState build() {
    _repository = ref.watch(wrongBookRepositoryProvider);
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    return const ReviewState();
  }

  Future<void> start(int categoryId) async {
    _categoryId = categoryId;
    state = const ReviewState();
    try {
      final List<WrongQuestion> questions = await _repository
          .loadReviewQuestions(categoryId);
      if (_disposed) {
        return;
      }
      state = ReviewState(loading: false, questions: questions);
    } catch (_) {
      if (_disposed) {
        return;
      }
      state = const ReviewState(loading: false, failed: true);
    }
  }

  void reveal() {
    if (state.current == null || state.revealed || state.saving) {
      return;
    }
    state = state.copyWith(revealed: true);
  }

  /// 自评即写库：记住写 mastered + mastered_at，没记住两个字段都不动。
  /// 写库失败时停在该题并返回 false，不跳过继续（SPEC M6 2.3）。
  Future<bool> rate({required bool remembered}) async {
    final WrongQuestion? question = state.current;
    if (question == null || !state.revealed || state.saving) {
      return false;
    }
    state = state.copyWith(saving: true);
    if (remembered) {
      bool ok;
      try {
        ok = await _repository.setMastered(id: question.id, mastered: true);
      } catch (_) {
        ok = false;
      }
      if (!ok) {
        if (!_disposed) {
          state = state.copyWith(saving: false);
        }
        return false;
      }
    }
    if (_disposed) {
      return true;
    }
    state = state.copyWith(
      index: state.index + 1,
      revealed: false,
      remembered: state.remembered + (remembered ? 1 : 0),
      forgotten: state.forgotten + (remembered ? 0 : 1),
      saving: false,
    );
    refreshCategory(ref, _categoryId);
    return true;
  }
}

final NotifierProvider<ReviewController, ReviewState> reviewControllerProvider =
    NotifierProvider<ReviewController, ReviewState>(ReviewController.new);
