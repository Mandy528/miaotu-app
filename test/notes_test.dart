import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miaotu/app/app_dependencies.dart';
import 'package:miaotu/core/db/app_database.dart';
import 'package:miaotu/core/media/question_image_picker.dart';
import 'package:miaotu/core/network/ai_client.dart';
import 'package:miaotu/core/network/ai_models.dart';
import 'package:miaotu/core/network/ai_response_parser.dart';
import 'package:miaotu/core/ui/app_bottom_nav.dart';
import 'package:miaotu/features/notes/application/notes_controller.dart';
import 'package:miaotu/features/notes/data/note_repository.dart';
import 'package:miaotu/features/notes/domain/note.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/fakes.dart';
import 'support/test_app.dart';
import 'support/ui_actions.dart';

/// 生成结果与列表卡共用的样本：Mock 默认笔记的三段内容。
const String _noteTitle = '二次函数闭区间最值';
const String _sectionHeading = '核心方法';
const String _firstPoint = '先把函数配方写成顶点式';

Future<int> insertNote(
  AppDatabase database, {
  required String title,
  required List<NoteSection> sections,
  required List<String> keywords,
  required int now,
  NoteSource source = NoteSource.text,
}) {
  return NoteRepository(database).insert(
    title: title,
    sections: sections,
    keywords: keywords,
    source: source,
    now: now,
  );
}

/// 打开「我的」→「复习笔记」（AC-01 的唯一入口）。
Future<void> openNotesPage(WidgetTester tester) async {
  await tapTab(tester, '我的');
  await tester.tap(find.byKey(const ValueKey<String>('profile-notes')));
  await tester.pumpAndSettle();
}

Future<void> tapNavBack(WidgetTester tester) async {
  await tester.tap(find.byIcon(LucideIcons.arrowLeft).first);
  await tester.pumpAndSettle();
}

Future<void> importText(WidgetTester tester, String text) async {
  await tester.tap(find.byKey(const ValueKey<String>('note-import')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey<String>('note-import-text')));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byKey(const ValueKey<String>('note-text-input')),
    text,
  );
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey<String>('note-text-submit')));
  await tester.pumpAndSettle();
}

Future<int> countNotes(AppDependencies dependencies) async {
  return NoteRepository(dependencies.database).count();
}

void main() {
  group('入口与导入', () {
    testWidgets('AC-01 我的页显示复习笔记入口与数量，底部 Tab 仍为五个', (
      WidgetTester tester,
    ) async {
      await pumpApp(tester);

      expect(appTabs, hasLength(5));
      await tapTab(tester, '我的');
      expect(find.text('复习笔记'), findsOneWidget);
      expect(find.text('0 条'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('profile-notes')));
      await tester.pumpAndSettle();

      expect(find.text('还没有笔记'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('note-import')), findsOneWidget);
      expect(
        find.byType(AppBottomNav),
        findsNothing,
        reason: '二级页面不显示底部 Tab',
      );
    });

    testWidgets('AC-02 导入弹层提供三项，取消不改动任何数据', (
      WidgetTester tester,
    ) async {
      final AppDependencies dependencies = await pumpApp(tester);
      await openNotesPage(tester);

      await tester.tap(find.byKey(const ValueKey<String>('note-import')));
      await tester.pumpAndSettle();
      expect(find.text('拍照'), findsOneWidget);
      expect(find.text('从相册选择'), findsOneWidget);
      expect(find.text('粘贴文字'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('note-import-cancel')));
      await tester.pumpAndSettle();

      expect(await tester.runAsync(() => countNotes(dependencies)), 0);
      expect(find.text('还没有笔记'), findsOneWidget);
    });

    testWidgets('AC-03 / AC-12 文字导入 → 详情内容 → 保存后列表卡与数量', (
      WidgetTester tester,
    ) async {
      final ScriptedAiClient ai = ScriptedAiClient();
      final AppDependencies dependencies = await pumpApp(
        tester,
        aiClient: ai,
      );
      await openNotesPage(tester);

      await importText(tester, '二次函数在闭区间上的最值');

      expect(ai.noteCalls, 1);
      expect(ai.lastNoteInput!.text, contains('二次函数'));
      expect(ai.lastNoteInput!.hasImage, isFalse);

      // AC-03：标题、至少一个分节（小节标题 + 要点）与关键词。
      expect(find.text(_noteTitle), findsOneWidget);
      expect(find.text(_sectionHeading), findsOneWidget);
      expect(find.text(_firstPoint), findsOneWidget);
      expect(find.text('二次函数'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('note-save')));
      await tester.pumpAndSettle();

      // AC-12：列表卡显示标题、摘要、来源与日期。
      expect(find.text(_noteTitle), findsOneWidget);
      expect(find.textContaining('文字 · '), findsOneWidget);
      expect(await tester.runAsync(() => countNotes(dependencies)), 1);

      await tapNavBack(tester);
      expect(find.text('1 条'), findsOneWidget);
    });

    testWidgets('AC-04 失败显示原因与重试，重试复用原资料且不重新选图', (
      WidgetTester tester,
    ) async {
      final FakeTempImageStore tempStore = FakeTempImageStore();
      final FakeQuestionImagePicker picker = FakeQuestionImagePicker(
        bytes: Uint8List.fromList(<int>[1, 2, 3, 4]),
      );
      final ScriptedAiClient ai = ScriptedAiClient(
        noteResponses: <String>[
          '{"title": "只有标题"}',
          MockAiResponses.defaultNoteJson,
        ],
      );
      final AppDependencies dependencies = await pumpApp(
        tester,
        aiClient: ai,
        imagePicker: picker,
        tempImageStore: tempStore,
      );
      await openNotesPage(tester);

      await tester.tap(find.byKey(const ValueKey<String>('note-import')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('note-import-camera')));
      await tester.pumpAndSettle();

      expect(find.text(NoteCopy.generateFailed), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('note-generate-retry')), findsOneWidget);
      expect(ai.noteCalls, 1);
      expect(picker.calls, <QuestionImageSource>[QuestionImageSource.camera]);
      // 失败时保留临时图，重试直接用同一份资料。
      expect(tempStore.files, hasLength(1));

      await tester.tap(find.byKey(const ValueKey<String>('note-generate-retry')));
      await tester.pumpAndSettle();

      expect(ai.noteCalls, 2);
      expect(ai.lastNoteInput!.hasImage, isTrue, reason: '重试请求仍携带图片');
      expect(picker.calls, hasLength(1), reason: '重试不要求重新拍');
      expect(tempStore.deleted, isNotEmpty);
      expect(tempStore.files, isEmpty, reason: '生成结束后临时文件被删除');

      await tester.tap(find.byKey(const ValueKey<String>('note-save')));
      await tester.pumpAndSettle();

      // AC-13：库里不存图片路径，只存来源类型。
      final List<String> columns = <String>[];
      await tester.runAsync(() async {
        final Database database = await dependencies.database.open();
        final List<Map<String, Object?>> info = await database.rawQuery(
          'PRAGMA table_info(notes)',
        );
        columns.addAll(
          info.map((Map<String, Object?> row) => '${row['name']}'),
        );
        final List<Map<String, Object?>> rows = await database.rawQuery(
          'SELECT source_type FROM notes',
        );
        expect(rows.single['source_type'], 'photo');
      });
      expect(columns.where((String name) => name.contains('image')), isEmpty);
    });
  });

  group('草稿与保存', () {
    testWidgets('AC-05 生成后未保存返回提示放弃，放弃则列表无新增', (
      WidgetTester tester,
    ) async {
      final AppDependencies dependencies = await pumpApp(
        tester,
        aiClient: ScriptedAiClient(),
      );
      await openNotesPage(tester);
      await importText(tester, '一段资料');

      await tapNavBack(tester);
      expect(find.text('放弃本次修改？'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('note-discard-confirm')));
      await tester.pumpAndSettle();

      expect(find.text('还没有笔记'), findsOneWidget);
      expect(await tester.runAsync(() => countNotes(dependencies)), 0);
    });

    testWidgets('未保存返回选「继续编辑」仍留在详情', (WidgetTester tester) async {
      await pumpApp(tester, aiClient: ScriptedAiClient());
      await openNotesPage(tester);
      await importText(tester, '一段资料');

      await tapNavBack(tester);
      await tester.tap(
        find.byKey(const ValueKey<String>('note-discard-cancel')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey<String>('note-save')), findsOneWidget);
    });

    testWidgets('已有笔记改动后返回同样提示放弃，放弃则改动不落库', (
      WidgetTester tester,
    ) async {
      final List<int> ids = <int>[];
      final AppDependencies dependencies = await pumpApp(
        tester,
        seed: (AppDependencies deps) async {
          ids.add(
            await insertNote(
              deps.database,
              title: '原始标题',
              sections: const <NoteSection>[
                NoteSection(heading: '小节', points: <String>['原始要点']),
              ],
              keywords: const <String>['关键词'],
              now: 1000,
            ),
          );
        },
      );
      await openNotesPage(tester);
      await tester.tap(find.byKey(ValueKey<String>('note-card-${ids.single}')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey<String>('note-detail-title')),
        '没保存的标题',
      );
      await tester.pump();
      await tapNavBack(tester);
      expect(find.text('放弃本次修改？'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('note-discard-confirm')));
      await tester.pumpAndSettle();

      expect(find.text('原始标题'), findsOneWidget);
      final List<Note> stored = <Note>[];
      await tester.runAsync(() async {
        stored.addAll(await NoteRepository(dependencies.database).loadAll());
      });
      expect(stored.single.title, '原始标题');
    });

    testWidgets('AC-07 修改标题与要点后保存，重新打开内容一致', (
      WidgetTester tester,
    ) async {
      final List<int> ids = <int>[];
      final AppDependencies dependencies = await pumpApp(
        tester,
        seed: (AppDependencies deps) async {
          ids.add(
            await insertNote(
              deps.database,
              title: '化学方程式',
              sections: const <NoteSection>[
                NoteSection(heading: '配平步骤', points: <String>['先写反应物']),
              ],
              keywords: const <String>['氧化还原'],
              now: 1000,
            ),
          );
        },
      );
      await openNotesPage(tester);

      await tester.tap(find.byKey(ValueKey<String>('note-card-${ids.single}')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey<String>('note-detail-title')),
        '改后的标题',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('note-point-0-0')),
        '改后的要点',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('note-save')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(ValueKey<String>('note-card-${ids.single}')));
      await tester.pumpAndSettle();
      expect(find.text('改后的标题'), findsOneWidget);
      expect(find.text('改后的要点'), findsOneWidget);

      final List<Note> stored = <Note>[];
      await tester.runAsync(() async {
        stored.addAll(await NoteRepository(dependencies.database).loadAll());
      });
      expect(stored.single.title, '改后的标题');
      expect(stored.single.sections.single.points.single, '改后的要点');
    });

    testWidgets('AC-06 保存后重启应用仍在', (WidgetTester tester) async {
      final Directory dir = Directory.systemTemp.createTempSync('miaotu-notes-');
      addTearDown(() {
        try {
          if (dir.existsSync()) {
            dir.deleteSync(recursive: true);
          }
        } on FileSystemException {
          // Windows 上库文件可能仍被占用，清理失败不影响结论。
        }
      });
      final String path = '${dir.path}/miaotu.db';
      AppDatabase openFileDatabase() => AppDatabase(
        factory: databaseFactoryFfiNoIsolate,
        resolvePath: () async => path,
      );

      final AppDependencies first = await pumpApp(
        tester,
        database: openFileDatabase(),
        aiClient: ScriptedAiClient(),
      );
      await openNotesPage(tester);
      await importText(tester, '一段资料');
      await tester.tap(find.byKey(const ValueKey<String>('note-save')));
      await tester.pumpAndSettle();
      expect(find.text(_noteTitle), findsOneWidget);

      // 模拟杀进程重开：拆掉应用根、关闭库，再用同一个库文件启动。
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(first.database.close);

      await pumpApp(tester, database: openFileDatabase());
      await tapTab(tester, '我的');
      expect(find.text('1 条'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('profile-notes')));
      await tester.pumpAndSettle();
      expect(find.text(_noteTitle), findsOneWidget);
    });

    testWidgets('AC-08 删除需二次确认，确认后返回列表且数量减 1', (
      WidgetTester tester,
    ) async {
      final List<int> ids = <int>[];
      await pumpApp(
        tester,
        seed: (AppDependencies deps) async {
          ids.add(
            await insertNote(
              deps.database,
              title: '要删的笔记',
              sections: const <NoteSection>[
                NoteSection(heading: '小节', points: <String>['要点']),
              ],
              keywords: const <String>['关键词'],
              now: 1000,
            ),
          );
        },
      );
      await openNotesPage(tester);
      await tester.tap(find.byKey(ValueKey<String>('note-card-${ids.single}')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('note-delete')));
      await tester.pumpAndSettle();
      expect(find.text('删除后不可恢复，标题、分节与关键词都会一起消失。'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('note-delete-confirm')),
      );
      await tester.pumpAndSettle();

      expect(find.text('还没有笔记'), findsOneWidget);
      await tapNavBack(tester);
      expect(find.text('0 条'), findsOneWidget);
    });
  });

  group('搜索', () {
    Future<void> prepare(WidgetTester tester, List<int> ids) async {
      await pumpApp(
        tester,
        seed: (AppDependencies deps) async {
          ids.add(
            await insertNote(
              deps.database,
              title: '二次函数最值',
              sections: const <NoteSection>[
                NoteSection(heading: '方法', points: <String>['先配方再比较']),
              ],
              keywords: const <String>['闭区间'],
              now: 3000,
            ),
          );
          ids.add(
            await insertNote(
              deps.database,
              title: '英语作文模板',
              sections: const <NoteSection>[
                NoteSection(heading: '结构', points: <String>['开头句要有观点']),
              ],
              keywords: const <String>['作文'],
              now: 2000,
            ),
          );
          ids.add(
            await insertNote(
              deps.database,
              title: '化学方程式',
              sections: const <NoteSection>[
                NoteSection(heading: '步骤', points: <String>['先配平再说']),
              ],
              keywords: const <String>['氧化还原'],
              now: 1000,
            ),
          );
        },
      );
      await openNotesPage(tester);
    }

    Future<void> search(WidgetTester tester, String query) async {
      await tester.enterText(
        find.byKey(const ValueKey<String>('note-search')),
        query,
      );
      await tester.pump();
    }

    testWidgets('AC-09 标题、要点、关键词都参与命中', (WidgetTester tester) async {
      final List<int> ids = <int>[];
      await prepare(tester, ids);

      await search(tester, '英语');
      expect(find.text('英语作文模板'), findsOneWidget);
      expect(find.text('二次函数最值'), findsNothing);

      await search(tester, '配平');
      expect(find.text('化学方程式'), findsOneWidget);
      expect(find.text('英语作文模板'), findsNothing);

      await search(tester, '氧化还原');
      expect(find.text('化学方程式'), findsOneWidget);
      expect(find.text('二次函数最值'), findsNothing);
    });

    testWidgets('AC-10 多关键词空格分隔需全部命中', (WidgetTester tester) async {
      final List<int> ids = <int>[];
      await prepare(tester, ids);

      await search(tester, '二次 配方');
      expect(find.text('二次函数最值'), findsOneWidget);
      expect(find.text('英语作文模板'), findsNothing);

      await search(tester, '二次 配平');
      for (final int id in ids) {
        expect(find.byKey(ValueKey<String>('note-card-$id')), findsNothing);
      }
      expect(find.text('没有找到相关笔记'), findsOneWidget);
    });

    testWidgets('AC-11 无匹配显示提示，清空后列表恢复', (
      WidgetTester tester,
    ) async {
      final List<int> ids = <int>[];
      await prepare(tester, ids);

      await search(tester, '不存在的关键词');
      expect(find.text('没有找到相关笔记'), findsOneWidget);

      await search(tester, '');
      expect(find.text('没有找到相关笔记'), findsNothing);
      expect(find.text('二次函数最值'), findsOneWidget);
      expect(find.text('英语作文模板'), findsOneWidget);
      expect(find.text('化学方程式'), findsOneWidget);
    });
  });

  group('生成中与契约', () {
    testWidgets('AC-04 生成过程中显示加载状态', (WidgetTester tester) async {
      final ScriptedAiClient ai = ScriptedAiClient(
        noteDelay: const Duration(milliseconds: 300),
      );
      await pumpApp(tester, aiClient: ai);
      await openNotesPage(tester);

      await tester.tap(find.byKey(const ValueKey<String>('note-import')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('note-import-text')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('note-text-input')),
        '一段资料',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('note-text-submit')));
      await tester.pump();
      await tester.pump();

      expect(find.text('正在整理笔记'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text(_noteTitle), findsOneWidget);
    });

    test('契约：合法响应解析为标题 + 分节 + 关键词', () {
      final NoteDraft draft = AiResponseParser.parseNote(
        MockAiResponses.defaultNoteJson,
      );
      expect(draft.title, _noteTitle);
      expect(draft.sections.first.heading, _sectionHeading);
      expect(draft.sections.first.points.first, _firstPoint);
      expect(draft.keywords, <String>['二次函数', '闭区间', '最值']);
    });

    test('契约：缺字段或类型不符直接失败，不做补全', () {
      expect(
        () => AiResponseParser.parseNote('{"title": "只有标题"}'),
        throwsA(isA<AiParseException>()),
      );
      expect(
        () => AiResponseParser.parseNote(
          '{"title": "t", "sections": [], "keywords": []}',
        ),
        throwsA(isA<AiParseException>()),
      );
      expect(
        () => AiResponseParser.parseNote(
          '{"title": "t", "sections": [{"heading": "h"}], "keywords": []}',
        ),
        throwsA(isA<AiParseException>()),
      );
      expect(
        () => AiResponseParser.parseNote(
          '{"title": "t", "sections": [{"heading": "h", "points": [1]}],'
          ' "keywords": []}',
        ),
        throwsA(isA<AiParseException>()),
      );
      expect(
        () => AiResponseParser.parseNote(
          '{"title": "t", "sections": [{"heading": "h", "points": ["p"]}]}',
        ),
        throwsA(isA<AiParseException>()),
      );
    });
  });

  group('数据层', () {
    test('列表按 updated_at 倒序返回', () async {
      sqfliteFfiInit();
      final AppDatabase database = AppDatabase(
        factory: databaseFactoryFfiNoIsolate,
        singleInstance: false,
        resolvePath: () async => inMemoryDatabasePath,
      );
      await database.open();
      final NoteRepository repository = NoteRepository(database);
      await repository.insert(
        title: '旧笔记',
        sections: const <NoteSection>[
          NoteSection(heading: 'h', points: <String>['p']),
        ],
        keywords: const <String>['k'],
        source: NoteSource.text,
        now: 1000,
      );
      await repository.insert(
        title: '新笔记',
        sections: const <NoteSection>[
          NoteSection(heading: 'h', points: <String>['p']),
        ],
        keywords: const <String>['k'],
        source: NoteSource.album,
        now: 2000,
      );

      final List<Note> notes = await repository.loadAll();
      await database.close();

      expect(notes.map((Note note) => note.title), <String>['新笔记', '旧笔记']);
      expect(notes.first.source, NoteSource.album);
    });
  });
}
