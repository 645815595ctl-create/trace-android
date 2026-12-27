/// 应用版本信息。每次发布都要与 pubspec.yaml 的 version 保持一致。
class AppInfo {
  const AppInfo._();

  static const String name = '时迹体验版';

  /// 语义化版本，对应 pubspec.yaml 中 `+` 前的部分。
  static const String version = '1.5.0';

  /// 构建号，对应 pubspec.yaml 中 `+` 后的部分，只增不减。
  static const String build = '44';

  static const String versionLabel = 'v$version';

  static const String tagline = '记录时间，也记录你';
}
