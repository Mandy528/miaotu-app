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
    this.categories = const <WrongCategory>[],
  });

  final bool loading;
  final List<WrongCategory> categories;

  bool get hasCategories => categories.isNotEmpty;

  WrongBookState copyWith({bool? loading, List<WrongCategory>? categories}) {
    return WrongBookState(
      loading: loading ?? this.loading,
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
      state = state.copyWith(categories: categories, loading: false);
    } catch (_) {
      if (_disposed) {
        return;
      }
      state = state.copyWith(loading: false);
    }
  }

  /// 新建分类后立即重新聚合，回到列表即可看到新分类（题数 0）。
  Future<int> createCategory(String name) async {
    final int id = await _repository.createCategory(name.trim());
    await reload();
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
    return true;
  }
}

final NotifierProvider<WrongBookController, WrongBookState>
wrongBookControllerProvider =
    NotifierProvider<WrongBookController, WrongBookState>(
      WrongBookController.new,
    );

/// 二级页面按 id 直接查询：每次进入都重新读库，不做跨页缓存。
final wrongBookQuestionsProvider = FutureProvider.autoDispose
    .family<List<WrongQuestion>, int>((Ref ref, int categoryId) {
      return ref.watch(wrongBookRepositoryProvider).loadQuestions(categoryId);
    });

final wrongQuestionProvider = FutureProvider.autoDispose
    .family<WrongQuestion?, int>((Ref ref, int id) {
      return ref.watch(wrongBookRepositoryProvider).loadQuestion(id);
    });

final wrongCategoryProvider = FutureProvider.autoDispose
    .family<WrongCategory?, int>((Ref ref, int id) {
      return ref.watch(wrongBookRepositoryProvider).loadCategory(id);
    });
