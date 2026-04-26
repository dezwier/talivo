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

// Temporary AGP compatibility shim:
// flutter_app_badger 1.5.0 does not declare `namespace`, required by newer AGP.
subprojects {
    if (name != "flutter_app_badger") return@subprojects
    pluginManager.withPlugin("com.android.library") {
        val androidExtension = extensions.findByName("android") ?: return@withPlugin
        val getNamespace =
            androidExtension.javaClass.methods.find {
                it.name == "getNamespace" && it.parameterCount == 0
            } ?: return@withPlugin
        val setNamespace =
            androidExtension.javaClass.methods.find {
                it.name == "setNamespace" && it.parameterCount == 1
            } ?: return@withPlugin
        val currentNamespace = getNamespace.invoke(androidExtension) as? String
        if (currentNamespace.isNullOrBlank()) {
            setNamespace.invoke(androidExtension, "fr.g123k.flutter_app_badger")
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
