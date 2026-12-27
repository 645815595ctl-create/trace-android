# 第三方组件与隐私说明

时迹体验版的 PolyForm Noncommercial 许可限于原创代码、图形与声音。下列组件保留各自的著作权、许可和使用条款。

## 课表识别

Flutter 插件 google_mlkit_text_recognition 0.13.1 与 google_mlkit_commons 0.8.1 使用 MIT 许可。Android 工程通过 Google Maven 引入 com.google.mlkit 的 text-recognition 和 text-recognition-chinese 16.0.1。SDK 和模型另受 Google 条款约束，插件的 MIT 许可不覆盖它们。请勿拆出或单独分发模型。适用条款见下方官方页面。

Google 说明输入的图片、文字和识别结果在设备端处理。SDK 还包含检查更新、兼容性和诊断的通信逻辑，涉及设备及应用信息、标识符、耗时、图像格式和分辨率、输入输出大小及错误等使用指标。本项目发行构建移除 INTERNET 权限，识别模型随应用安装。系统服务、用户自行选择的云相册等仍可能使用网络。

- https://developers.google.com/ml-kit/vision/text-recognition/v2/android
- https://developers.google.com/ml-kit/terms
- https://developers.google.com/terms
- https://developers.google.com/ml-kit/android-data-disclosure
- https://policies.google.com/privacy

## 许可原文索引

- 随包的 third_party/android/NOTICES.txt 收录 Android 依赖解析清单、依赖自带的第三方通知、Flutter SDK 许可和 Dart 锁定依赖的许可材料，包含开发依赖。相同许可文本按来源合并。
- Flutter 随构建生成的 NOTICES.Z 另可通过「隐私与许可 → Flutter 组件许可」浏览。Flutter 与 Dart 作者的 BSD 条款、Material 字体、Cupertino Icons、image_picker、flutter_local_notifications、shared_preferences 等适用各自许可。
- 农历计算使用 lunar 1.7.9，MIT，Copyright (c) 2021 6tail，原文另见源码 third_party/lunar/LICENSE。
- AndroidX、Kotlin 等包含 Apache 2.0 许可的组件。Gradle Wrapper 用于源码构建，发行 APK 不包含 Gradle 工具本身。源码 third_party/gradle 下保留其 LICENSE 和 NOTICE。
- 本项目使用原创应用图标、程序合成提示音和撕纸声。没有附带个人拍摄的图片、课表截图或语音录音。

若更新依赖，请根据新的锁文件和 Android 实际解析版本重新核对各方条款和通知。
