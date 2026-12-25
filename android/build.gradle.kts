// One set of Android build tools for the app and every package. Without this,
// each package downloads the versions it was written with. Keep these the same
// as the versions in settings.gradle.kts.
val androidGradlePluginVersion = "8.11.1"
val kotlinPluginVersion = "2.2.20"

subprojects {
    buildscript.configurations.configureEach {
        resolutionStrategy.force(
            "com.android.tools.build:gradle:$androidGradlePluginVersion",
            "org.jetbrains.kotlin:kotlin-gradle-plugin:$kotlinPluginVersion",
        )
    }
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
    configurations.all {
        resolutionStrategy {
            force("com.alphacephei:vosk-android:0.3.75")
            force("net.java.dev.jna:jna:5.17.0@aar")
            force("net.java.dev.jna:jna:5.17.0")
        }
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)

    afterEvaluate {
        if (plugins.hasPlugin("com.android.library")) {
            val android = extensions.findByType(com.android.build.api.dsl.LibraryExtension::class.java)
            if (android != null) {
                if (android.namespace == null) {
                    android.namespace = if (project.name == "vosk_flutter") {
                        "org.vosk.vosk_flutter"
                    } else {
                        "com.example.${project.name}"
                    }
                }
                android.compileSdk = 36
            }
        }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
