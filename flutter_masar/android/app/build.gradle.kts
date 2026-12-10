import java.io.FileInputStream
import java.util.Properties
plugins {
 id("com.android.application")
 id("kotlin-android")
 id("dev.flutter.flutter-gradle-plugin")
}
val signingProperties=Properties();val signingFile=rootProject.file("key.properties");if(signingFile.exists())signingProperties.load(FileInputStream(signingFile))
android {
 namespace="org.masar.focus";compileSdk=flutter.compileSdkVersion;ndkVersion=flutter.ndkVersion
 compileOptions { sourceCompatibility=JavaVersion.VERSION_17;targetCompatibility=JavaVersion.VERSION_17 }
 kotlinOptions { jvmTarget=JavaVersion.VERSION_17.toString() }
 defaultConfig { applicationId="org.masar.focus";minSdk=flutter.minSdkVersion;targetSdk=flutter.targetSdkVersion;versionCode=flutter.versionCode;versionName=flutter.versionName }
 signingConfigs { create("release") { keyAlias=signingProperties["keyAlias"] as String;keyPassword=signingProperties["keyPassword"] as String;storeFile=rootProject.file(signingProperties["storeFile"] as String);storePassword=signingProperties["storePassword"] as String;storeType=signingProperties["storeType"] as String } }
 buildTypes { release { signingConfig=signingConfigs.getByName("release") } }
}
flutter { source="../.." }
