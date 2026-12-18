-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Flutter embedding references Play Core classes for deferred components
# (dynamic feature delivery). This app builds plain APKs and does not use
# deferred components, so R8 missing-class errors are suppressed here.
-dontwarn com.google.android.play.core.**
