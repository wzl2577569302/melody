allprojects {
    repositories {
        google()
        mavenCentral()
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
}
subprojects {
    project.evaluationDependsOn(":app")
}
// 强制所有插件子项目（on_audio_query_android 等）使用 compileSdk 36。
// 否则 androidx.fragment:fragment 1.7.x 会因插件仍用 android-33 而报错。
// 用 plugins.withId 在插件应用阶段配置（afterEvaluate 在已评估项目上会报错）。
subprojects {
    listOf("com.android.library", "com.android.application").forEach { pid ->
        plugins.withId(pid) {
            val ext = extensions.getByName("android")
            // AGP 9.x: setCompileSdk(Integer) 因 compileSdk 为 Int? 可空属性
            try {
                ext.javaClass.getMethod("setCompileSdk", Integer::class.java).invoke(ext, 36)
            } catch (_: NoSuchMethodException) {
                try {
                    ext.javaClass.getMethod("setCompileSdk", Integer.TYPE).invoke(ext, 36)
                } catch (_: NoSuchMethodException) {
                    // 兜底：compileSdkVersion(int) legacy 方法
                    ext.javaClass.getMethod("compileSdkVersion", Integer.TYPE).invoke(ext, 36)
                }
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
