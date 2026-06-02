# Keep all ML Kit classes
-keep class com.google.mlkit.** { *; }

# Keep Text Recognition options (all languages)
-keep class com.google.mlkit.vision.text.chinese.** { *; }
-keep class com.google.mlkit.vision.text.japanese.** { *; }
-keep class com.google.mlkit.vision.text.korean.** { *; }
-keep class com.google.mlkit.vision.text.devanagari.** { *; }

# Keep Face Detection, Pose Detection, Object Detection, Selfie Segmentation
-keep class com.google.mlkit.vision.face.** { *; }
-keep class com.google.mlkit.vision.pose.** { *; }
-keep class com.google.mlkit.vision.objects.** { *; }
-keep class com.google.mlkit.vision.selfiesegmentation.** { *; }

# Keep Digital Ink and Entity Extraction
-keep class com.google.mlkit.vision.digitalink.** { *; }
-keep class com.google.mlkit.nl.entityextraction.** { *; }

# General rules for reflection / dynamic calls
-keepattributes Signature, *Annotation*
-keepclassmembers class * {
    @com.google.mlkit.** *;
}
-keepclassmembers class * {
    public <init>(...);
}

# Suppress warnings
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.vision.**
