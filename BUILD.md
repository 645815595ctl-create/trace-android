# 从源码构建时迹体验版

## 已验证的环境

| 组件 | 版本 |
| --- | --- |
| Flutter stable / Dart | 3.50.0 / 3.14.0 |
| JDK | 17 |
| Android SDK | 平台 37、Build Tools 37.0.0、Platform Tools |
| Gradle Wrapper / Android Gradle Plugin | 9.5.0 / 9.3.1 |
| Kotlin | 2.4.20 |
| Android | minSdk 24，targetSdk 36 |

安装 Flutter 的 Android 工具链，设置 JAVA_HOME 与 ANDROID_HOME。确保 Flutter 和 Android SDK 的命令在 PATH 中，再在项目根目录执行以下命令。首次构建需要联网从官方仓库下载依赖。Android SDK 请按其许可安装，项目不附 SDK 或识别模型的单独副本。

```sh
flutter doctor -v
flutter pub get --enforce-lockfile
flutter test --no-pub --reporter expanded
flutter build apk --release --no-pub
```

依赖已完整缓存时，可用 `flutter pub get --offline --enforce-lockfile`。应用运行时的离线能力与开发机能否离线构建是两件事。工程已提供 Gradle Wrapper，发行构建保留 R8 和资源收缩。Flutter 会在本地生成 android/local.properties 和插件注册文件。请勿提交这些文件。

## 签署自己的测试包

发行构建不使用调试密钥。实际输出为 `build/app/outputs/flutter-apk/app-release.apk`，签名前不能安装。以下示例适用于 macOS 或 Linux，使用你自行保管的密钥。命令通过交互提示读取密码。首次生成密钥前，请确认目标文件不存在。后续更新需复用相同密钥，并提高 pubspec.yaml 的构建号，同步更新 lib/core/app_info.dart。

```sh
umask 077
mkdir -p "$HOME/.android-signing"
keytool -genkeypair -keystore "$HOME/.android-signing/my-trace.p12" -storetype PKCS12 -alias my-trace -keyalg RSA -keysize 4096 -validity 15000
```

```sh
BT="$ANDROID_HOME/build-tools/37.0.0"
APK=build/app/outputs/flutter-apk/app-release.apk
"$BT/zipalign" -c -P 16 4 "$APK"
"$BT/apksigner" sign --ks "$HOME/.android-signing/my-trace.p12" --ks-key-alias my-trace --v4-signing-enabled false --out build/my-trace.apk "$APK"
"$BT/apksigner" verify --verbose --print-certs build/my-trace.apk
"$BT/aapt" dump badging build/my-trace.apk
```

不要把密码、密钥、签名配置或电脑绝对路径加入仓库。使用自己的密钥无法覆盖安装公开发行包。建议在空白测试设备上安装，避免为了换签名删除本地记录。自签包校验值会随密钥和构建环境改变。

## 分发前检查

1. 在无个人标识的干净目录构建。Dart 的 AOT 产物可能保留生成的注册器路径。逐架构检查 libapp.so 和 APK 中其余资源，排除真实主目录、测试数据和照片。
2. 核对最终应用 ID、签名证书、支持的架构、备份规则及合并权限。调试工具可能需要网络，发行版清单会移除联网和读取网络状态的权限。
3. 首次断网启动，跳过通知，确认没有用户记录。使用合成课表走完选图、识别、核对、保存与重开。检查通知拒绝与允许、日历授权、暗色降级、草稿和导航。
4. 更新依赖后用 `cd android && ./gradlew :app:dependencies --configuration releaseRuntimeClasspath` 核对解析结果。同步更新 THIRD_PARTY_NOTICES.md 和 third_party 下的许可。Google ML Kit 的 SDK 和模型适用独立条款，参见[官方说明](https://developers.google.com/ml-kit/terms)。
5. 分发时须保留 [LICENSE](LICENSE) 及 [NOTICE](NOTICE) 所列的必需声明。不得将第三方组件改标为本项目许可。
