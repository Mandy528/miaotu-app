import 'package:material_ui/material_ui.dart';

/// DESIGN.md 8 IP 插画：只使用用户提供的原图导出素材，等比显示。
enum AppIpVariant {
  /// 头部到肩胸，用于首页空状态（120）。
  shoulder('assets/images/ip_shoulder.png'),

  /// 紧凑头像：裁切至肩部并留出头顶留白，专用于首页悬浮按钮（56）。
  avatar('assets/images/ip_avatar.png'),

  /// 正面全身，用于「我的」页头部（72）。
  fullBody('assets/images/ip_profile.png');

  const AppIpVariant(this.assetPath);

  final String assetPath;
}

class AppIpImage extends StatelessWidget {
  const AppIpImage({
    super.key,
    required this.variant,
    required this.size,
    this.fit = BoxFit.contain,
  });

  final AppIpVariant variant;
  final double size;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      variant.assetPath,
      width: size,
      height: size,
      fit: fit,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
    );
  }
}
