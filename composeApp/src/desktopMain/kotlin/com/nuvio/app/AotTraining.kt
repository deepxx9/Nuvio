package com.nuvio.app

import kotlin.system.exitProcess

private const val AotTrainingExitProperty = "nuvio.desktop.aotTrainingExitMs"

/**
 * Build-time only: when `-Dnuvio.desktop.aotTrainingExitMs=<ms>` is set, exit normally after
 * that long. The Windows ARM64 release build launches the packaged app once in this mode with
 * `-XX:AOTMode=record` so the JDK can write an AOT cache (JEP 483/514/515) from a real startup.
 * The JVM writes its recording only on a normal exit, which is why this calls exitProcess.
 * Without the property this does nothing.
 */
internal fun startAotTrainingTimerIfRequested() {
    val exitAfterMs = System.getProperty(AotTrainingExitProperty)?.toLongOrNull() ?: return
    Thread({
        Thread.sleep(exitAfterMs.coerceAtLeast(1_000))
        exitProcess(0)
    }, "nuvio-aot-training-exit").apply {
        isDaemon = true
        start()
    }
}
