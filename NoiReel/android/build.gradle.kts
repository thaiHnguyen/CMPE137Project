import org.gradle.api.tasks.Delete
import org.gradle.kotlin.dsl.configure
import org.jetbrains.kotlin.gradle.tasks.KotlinCompile

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// Places generated Android files in Flutter's shared build directory.
val newBuildDirectory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()

rootProject.layout.buildDirectory.value(newBuildDirectory)

subprojects {
    val newSubprojectBuildDirectory =
        newBuildDirectory.dir(project.name)

    project.layout.buildDirectory.value(
        newSubprojectBuildDirectory
    )

    project.evaluationDependsOn(":app")

    // Most modules use Java/Kotlin 17.
    // tflite_flutter currently compiles its Java code for 11,
    // so its Kotlin target must also remain 11.
    tasks.withType<KotlinCompile>().configureEach {
        compilerOptions {
            jvmTarget.set(
                if (
                    project.name == "tflite_flutter" ||
                    project.name.startsWith("google_mlkit")
                ) {
                    org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11
                } else {
                    org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
                }
            )
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}