import QtQuick
import Quickshell
import Quickshell.Io

// Thin wrapper over Quickshell.Io.Process so the shell never depends on
// anything richer than a child process:
//
//   Cmd { id: hypr }
//   hypr.run(["hyprctl", "dispatch", "workspace", "3"])      // fire and forget
//   hypr.read(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]) // emits output(text)
Process {
    id: cmd

    signal output(string text)

    function run(args) {
        cmd.command = args
        cmd.running = true
    }

    // Same as run(), but the caller waits for `onOutput` with the whole stdout.
    function read(args) {
        cmd.command = args
        cmd.running = true
    }

    stdout: StdioCollector {
        onStreamFinished: cmd.output(text)
    }
}
