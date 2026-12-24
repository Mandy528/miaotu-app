import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'design_tokens.dart';

/// DESIGN.md 6.2 输入框：白底、1px divider 边框、圆角 12、内边距 12×14、15 号文字。
/// 聚焦 primary 1.5px；错误 error 边框并在下方显示 13 号说明。
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.label,
    required this.hint,
    required this.controller,
    this.errorText,
    this.keyboardType,
    this.textInputAction,
    this.onChanged,
    this.minLines,
    this.maxLines = 1,
    this.height,
    this.textAlignVertical,
    this.maxLength,
    this.suffixIcon,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final String? errorText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;

  /// 行内右侧图标：API Key 的「临时查看明文」眼睛（SPEC M11 2.7）。
  final Widget? suffixIcon;

  /// 多行变体：不限行数时配合 [height] 固定高度（考试内容 96，SPEC M2 2.2 P-08）。
  final int? minLines;
  final int? maxLines;
  final double? height;
  final TextAlignVertical? textAlignVertical;

  /// 输入上限：超长直接截断、不报错（P-11 任务标题 60 字）。
  final int? maxLength;

  @override
  Widget build(BuildContext context) {
    final bool hasError = errorText != null;
    final Color borderColor = hasError ? AppColors.error : AppColors.divider;

    final Widget field = TextField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onChanged: onChanged,
      minLines: minLines,
      maxLines: maxLines,
      textAlignVertical: textAlignVertical,
      inputFormatters: maxLength == null
          ? null
          : <TextInputFormatter>[
              LengthLimitingTextInputFormatter(maxLength),
            ],
      cursorColor: AppColors.primaryDeep,
      style: AppTextStyles.body,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: AppTextStyles.body.copyWith(color: AppColors.textTertiary),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: AppColors.bg,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        constraints: const BoxConstraints(minHeight: 44),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: BorderSide(
            color: hasError ? AppColors.error : AppColors.primary,
            width: 1.5,
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(label, style: AppTextStyles.auxiliary),
        const SizedBox(height: 8),
        if (height != null) SizedBox(height: height, child: field) else field,
        if (hasError) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            errorText!,
            style: AppTextStyles.auxiliary.copyWith(color: AppColors.error),
          ),
        ],
      ],
    );
  }
}
