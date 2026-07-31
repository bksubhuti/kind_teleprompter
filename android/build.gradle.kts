allprojects {
    repositories {
        google()
        mavenCentral()
    }
    configurations.all {
        resolutionStrategy {
            force("com.alphacephei:vosk-android:0.3.75")
            // The JNA dependency is also updated in 0.3.75 as per the release notes, 
            // but forcing vosk-android should be enough if the new AAR pulls it in,
            // or we might need to force JNA as well if they explicitly depend on it.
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
