# flutter_local_notifications stores scheduled notifications with Gson.
-keep class com.dexterous.** { *; }
-keep class com.google.gson.** { *; }
-keepattributes Signature
-keepattributes *Annotation*
-keep class * extends com.google.gson.TypeAdapter
-keep class * implements com.google.gson.TypeAdapterFactory
-keep class * implements com.google.gson.JsonSerializer
-keep class * implements com.google.gson.JsonDeserializer

# Foreground service plugin
-keep class com.pravera.flutter_foreground_task.** { *; }

# Play Core (deferred components) referenced by the Flutter engine
-dontwarn com.google.android.play.core.**

# WorkManager (used by Google Mobile Ads) creates its Room database by
# reflection. Without these rules R8 removes the generated class and the app
# crashes at startup with "Failed to create an instance of WorkDatabase".
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class androidx.work.** { *; }
-keep class androidx.room.** { *; }
