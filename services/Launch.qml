pragma Singleton
import Quickshell

Singleton {
    function run(command, directory) {
        var context = { command: command, environment: { MALLOC_CONF: null, QS_NO_RESPAWN: null } }
        if (directory) context.workingDirectory = directory
        Quickshell.execDetached(context)
    }
}
