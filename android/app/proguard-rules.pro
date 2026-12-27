# ML Kit 的文字识别插件在 initialize() 里引用了所有语种的识别器，
# 而我们只打包中文 + 拉丁：其余语种的类不存在，需要显式忽略。
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.internal.mlkit_vision_**

# ML Kit 用反射做依赖注入（MlKitInitProvider），混淆或裁剪内部类会让
# 启动时抛 Unsatisfied dependency / ClassNotFoundException，因此整体保名。
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_** { *; }
-keep class com.google_mlkit_text_recognition.** { *; }
-keepnames class com.google.mlkit.** { *; }
-keepattributes *Annotation*, Signature, InnerClasses, EnclosingMethod
