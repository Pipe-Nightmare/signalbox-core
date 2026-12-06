import Foundation
import SignalboxCore

let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count == 3, arguments[1] == "--now-nanoseconds",
      let now = UInt64(arguments[2]) else {
    FileHandle.standardError.write(Data(
        "usage: signalbox-fixture <fixture.json> --now-nanoseconds <uint64>\n".utf8))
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
FileHandle.standardOutput.write(try environment.replay(url).json())
FileHandle.standardOutput.write(Data("\n".utf8))
