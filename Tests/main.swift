import Foundation

var passed = 0, failed = 0
var currentSuite = ""

func check(_ cond: Bool, _ msg: String, file: String = #fileID, line: Int = #line) {
    if cond { passed += 1 } else { failed += 1; print("  FAIL [\(currentSuite)] \(msg) (\(file):\(line))") }
}
func suite(_ name: String, _ body: () throws -> Void) {
    currentSuite = name
    do { try body() } catch { failed += 1; print("  FAIL [\(name)] threw \(error)") }
}
func tmpDir() -> URL {
    let u = FileManager.default.temporaryDirectory.appendingPathComponent("wsshow-tests-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
    return u
}

let filter = CommandLine.arguments.dropFirst().first
func run(_ name: String, _ f: () -> Void) { if filter == nil || name.contains(filter!) { f() } }

suite("harness") { check(true, "harness") }
runAllSuites()
print("\(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
