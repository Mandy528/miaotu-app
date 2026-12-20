import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// 待提交队列的临时图片接缝（SPEC M4 4）：
/// 入队时落盘并记录路径，成功后删文件并清空路径。
abstract interface class TempImageStore {
  Future<String> save(Uint8List bytes);

  Future<Uint8List?> read(String path);

  Future<void> delete(String path);
}

/// 生产实现：写在系统临时目录下的专用子目录，不进入相册与持久数据。
class FileTempImageStore implements TempImageStore {
  FileTempImageStore({Future<Directory> Function()? resolveDirectory})
    : _resolveDirectory = resolveDirectory ?? _defaultDirectory;

  static Future<Directory> _defaultDirectory() async {
    final Directory base = await getTemporaryDirectory();
    return Directory('${base.path}${Platform.pathSeparator}pending-images');
  }

  final Future<Directory> Function() _resolveDirectory;
  int _sequence = 0;

  @override
  Future<String> save(Uint8List bytes) async {
    final Directory directory = await _resolveDirectory();
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    _sequence += 1;
    final String name =
        '${DateTime.now().microsecondsSinceEpoch}-$_sequence.png';
    final File file = File('${directory.path}${Platform.pathSeparator}$name');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  @override
  Future<Uint8List?> read(String path) async {
    final File file = File(path);
    if (!await file.exists()) {
      return null;
    }
    return file.readAsBytes();
  }

  @override
  Future<void> delete(String path) async {
    final File file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }
}
