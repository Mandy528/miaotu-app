import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart' as picker;

/// 题目图片来源：拍照与相册（SPEC M3 F-001）。
enum QuestionImageSource { camera, album }

/// 已选中的题目图片：只保留内存字节，不持有文件。
class PickedQuestionImage {
  const PickedQuestionImage(this.bytes);

  final Uint8List bytes;
}

/// 图片选择接缝：由应用根注入，测试用替身替换（SPEC M3 5.1）。
abstract interface class QuestionImagePicker {
  Future<PickedQuestionImage?> pick(QuestionImageSource source);
}

/// 生产实现：调用系统相机 / 相册后立刻读入内存并删除临时文件，
/// 图片只在请求期间存在，不写库、不留长期文件（SPEC M3 2.5）。
class ImagePickerQuestionImagePicker implements QuestionImagePicker {
  const ImagePickerQuestionImagePicker(this._picker);

  final picker.ImagePicker _picker;

  @override
  Future<PickedQuestionImage?> pick(QuestionImageSource source) async {
    // SPEC M11 2.4：上传前压到长边 1024、JPEG 质量 80，控制 base64 体积。
    final picker.XFile? file = await _picker.pickImage(
      source: source == QuestionImageSource.camera
          ? picker.ImageSource.camera
          : picker.ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 80,
    );
    if (file == null) {
      return null;
    }
    final Uint8List bytes = await file.readAsBytes();
    final File temporary = File(file.path);
    if (await temporary.exists()) {
      await temporary.delete();
    }
    return PickedQuestionImage(bytes);
  }
}
