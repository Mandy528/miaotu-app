/// 展示层兜底：模型即使被要求不用 LaTeX，也可能残留数学定界符（SPEC M11 2.8）。
/// 渲染前剥掉 `\(` `\)` `\[` `\]` `$` `$$`，只做定界符清理，不改动正文。
abstract final class PlainText {
  static final RegExp _delimiters = RegExp(r'\\[\[\]\(\)]|\$\$?');

  static String stripMathDelimiters(String text) {
    if (!text.contains(r'\') && !text.contains(r'$')) {
      return text;
    }
    return text.replaceAll(_delimiters, '');
  }
}
