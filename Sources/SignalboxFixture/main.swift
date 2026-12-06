import Foundation
import SignalboxCore

var arguments = Array(CommandLine.arguments.dropFirst())
let mode = arguments.first
if mode == "compatibility" || mode == "snapshots" || mode == "protocol" || mode == "artifacts" || mode == "attempts" || mode == "results" || mode == "presentation" { arguments.removeFirst() }
guard arguments.count == 3, arguments[1] == "--now-nanoseconds",
      let now = UInt64(arguments[2]) else {
    FileHandle.standardError.write(Data(
        "usage: signalbox-fixture [compatibility|snapshots|protocol|artifacts|attempts|results|presentation] <fixture.json> --now-nanoseconds <uint64>\n".utf8))
    exit(64)
}
let url = URL(fileURLWithPath: arguments[0]).standardizedFileURL
let root = url.deletingLastPathComponent()
let environment = FixtureEnvironment(
    clock: FixedMonotonicClock(nanoseconds: now),
    roots: FixtureRoots(fixtures: root, artifacts: root, evidence: root),
    processIdentity: ProcessIdentity(machineID: "fixture", bootID: "fixture", processID: 0,
        startNanoseconds: 0),
    transport: FixtureOnlyEffects(), executor: FixtureOnlyEffects(), reader: FileFixtureReader())
// A readable unknown transcript is an inspection result, never a test/gate verdict.
let output: Data
switch mode {
case "compatibility": output = try environment.replayCompatibility(url).json()
case "presentation": output = try environment.replayPresentation(url).json()
case "snapshots": output = try environment.replaySnapshots(url).json()
case "results": output = try environment.replayResults(url).json()
case "attempts": output = try environment.replayAttempts(url).json()
case "artifacts": output = try environment.replayArtifacts(url).json()
case "protocol": output = try environment.replayProtocol(url).json()
default: output = try environment.replay(url).json()
}
FileHandle.standardOutput.write(output)
FileHandle.standardOutput.write(Data("\n".utf8))
