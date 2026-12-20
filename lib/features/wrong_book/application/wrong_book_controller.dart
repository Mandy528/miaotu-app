import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../data/wrong_book_repository.dart';
import '../domain/wrong_question.dart';

final Provider<WrongBookRepository> wrongBookRepositoryProvider =
    Provider<WrongBookRepository>((Ref ref) {
      return WrongBookRepository(ref.watch(appDependenciesProvider).database);
    });

/// 分类与题数的唯一状态：每次写入后重新聚合，不缓存旧计数（SPEC M3 2.4）。
@immutable
class WrongBookState {
  const WrongBookState({
    this.loading = true,
    this.failed = false,
    this.categories = const <WrongCategory>[],
  });

  final bool loading;

  /// 数据库打不开（含迁移失败）：页面必须明确提示，不能静默当成空列表。
  final bool failed;
  final List<WrongCategory> categories;

  bool get hasCategories => categories.isNotEmpty;

  WrongBookState copyWith({
    bool? loading,
    bool? failed,
    List<WrongCategory>? categories,
  }) {
    return WrongBookState(
      loading: loading ?? this.loading,
      failed: failed ?? this.failed,
      categories: categories ?? this.categories,
    );
  }
}

class WrongBookController extends Notifier<WrongBookState> {
  late WrongBookRepository _repository;
  bool _disposed = false;

  @override
  WrongBookState build() {
    _repository = ref.watch(wrongBookRepositoryProvider);
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    Future<void>.microtask(reload);
    return const WrongBookState();
  }

  Future<void> reload() async {
    try {
      final List<WrongCategory> categories = await _repository.loadCategories();
      if (_disposed) {
        return;
      }
      state = state.copyWith(
        categories: categories,
        loading: false,
        failed: false,
      );
    } catch (_) {
      if (_disposed) {
        return;
      }
      state = state.copyWith(loading: false, failed: true);
    }
  }

  /// 新建分类后立即重新聚合，回到列表即可看到新分类（题数 0）。
  Future<int> createCategory(String name) async {
    final int id = await _repository.createCategory(name.trim());
    await reload();
    ref.invalidate(wrongCategoriesProvider);
    return id;
  }

  /// 录入一条错题：单事务写入，成功后刷新分类题数。
  Future<bool> saveQuestion({
    required int categoryId,
    required WrongQuestionDraft draft,
  }) async {
    try {
      await _repository.insertQuestion(categoryId: categoryId, draft: draft);
    } catch (_) {
      return false;
    }
    await reload();
    refreshCategory(ref, categoryId);
    return true;
  }

  /// 标记 / 取消掌握：写库成功后所有读同一字段的页面一起刷新。
  Future<bool> setMastered({
    required int id,
    required int categoryId,
    required bool mastered,
  }) async {
    bool ok;
    try {
      ok = await _repository.setMastered(id: id, mastered: mastered);
    } catch (_) {
      return false;
    }
    if (!ok) {
      return false;
    }
    refreshQuestion(ref, id);
    refreshCategory(ref, categoryId);
    await reload();
    return true;
  }

  /// 移动到其他分类：详情与列表的分类归属同步更新。
  Future<bool> moveQuestion({
    required int id,
    required int fromCategoryId,
    required int toCategoryId,
  }) async {
    bool ok;
    try {
      ok = await _repository.moveToCategory(id: id, categoryId: toCategoryId);
    } catch (_) {
      return false;
    }
    if (!ok) {
      return false;
    }
    refreshQuestion(ref, id);
    refreshCategory(ref, fromCategoryId);
    refreshCategory(ref, toCategoryId);
    await reload();
    return true;
  }

  /// 删除单题：只删这一条，不动分类（SPEC M6 2.4）。
  Future<bool> deleteQuestion({
    required int id,
    required int categoryId,
  }) async {
    bool ok;
    try {
      ok = await _repository.deleteQuestion(id);
    } catch (_) {
      return false;
    }
    if (!ok) {
      return false;
    }
    refreshQuestion(ref, id);
    refreshCategory(ref, categoryId);
    await reload();
    return true;
  }
}

/// 让所有读同一事实的页面重新读库：列表（两种筛选）、数量胶囊、分类题数。
void refreshCategory(Ref ref, int categoryId) {
  ref.invalidate(wrongQuestionCountsProvider(categoryId));
  ref.invalidate(
    wrongBookQuestionsProvider((categoryId: categoryId, mastered: false)),
  );
  ref.invalidate(
    wrongBookQuestionsProvider((categoryId: categoryId, mastered: true)),
  );
  ref.invalidate(wrongCategoryProvider(categoryId));
}

void refreshQuestion(Ref ref, int id) {
  ref.invalidate(wrongQuestionProvider(id));
}

final NotifierProvider<WrongBookController, WrongBookState>
wrongBookControllerProvider =
    NotifierProvider<WrongBookController, WrongBookState>(
      WrongBookController.new,
    );

/// 列表筛选键：分类 + 掌握状态；掌握状态直接进查询条件，页面不留副本。
typedef QuestionFilter = ({int categoryId, bool mastered});

/// 二级页面按 id 直接查询：每次进入都重新读库，不做跨页缓存。
final wrongBookQuestionsProvider = FutureProvider.autoDispose
    .family<List<WrongQuestion>, QuestionFilter>((
      Ref ref,
      QuestionFilter filter,
    ) {
      return ref
          .watch(wrongBookRepositoryProvider)
          .loadQuestions(
            categoryId: filter.categoryId,
            mastered: filter.mastered,
          );
    });

final wrongQuestionCountsProvider = FutureProvider.autoDispose
    .family<WrongQuestionCounts, int>((Ref ref, int categoryId) {
      return ref.watch(wrongBookRepositoryProvider).loadCounts(categoryId);
    });

/// 全部分类：移动题目时选择目标分类用。
final wrongCategoriesProvider =
    FutureProvider.autoDispose<List<WrongCategory>>((Ref ref) {
      return ref.watch(wrongBookRepositoryProvider).loadCategories();
    });

final wrongQuestionProvider = FutureProvider.autoDispose
    .family<WrongQuestion?, int>((Ref ref, int id) {
      return ref.watch(wrongBookRepositoryProvider).loadQuestion(id);
    });

final wrongCategoryProvider = FutureProvider.autoDispose
    .family<WrongCategory?, int>((Ref ref, int id) {
      return ref.watch(wrongBookRepositoryProvider).loadCategory(id);
    });
