// Run only as the desktop user. Never select or enable input sources here.
import AppKit
import InputMethodKit

let bundle = "im.rime.inputmethod.Squirrel"
let path = "/Library/Input Methods/Squirrel.app/Contents/MacOS/Squirrel"
func processes(atInstalledPath: Bool = true) -> [NSRunningApplication] {
  NSRunningApplication.runningApplications(withBundleIdentifier: bundle).filter {
    guard !atInstalledPath || $0.executableURL?.path == path else { return false }
    var info = proc_bsdinfo()
    let size = Int32(MemoryLayout.size(ofValue: info))
    guard proc_pidinfo($0.processIdentifier, PROC_PIDTBSDINFO, 0, &info, size) == size
    else { exit(2) }
    return info.pbi_uid == getuid()
  }
}

func modes() -> [String] {
  let sources = TISCreateInputSourceList(nil, false).takeRetainedValue() as! [TISInputSource]
  return sources.compactMap {
    guard let ref = TISGetInputSourceProperty($0, kTISPropertyInputSourceID) else { return nil }
    let id = Unmanaged<CFString>.fromOpaque(ref).takeUnretainedValue() as String
    return id == bundle || id.hasPrefix(bundle + ".") ? id : nil
  }.sorted()
}

guard getuid() != 0 else { exit(2) }
switch CommandLine.arguments.dropFirst().first {
case "status":
  print(processes().isEmpty ? "idle" : "running")
case "modes":
  print(modes().joined(separator: ","))
case "stop":
  // The shell matched the mapped executable. A renamed bundle may have a stale URL.
  guard CommandLine.arguments.count == 3, let pid = Int32(CommandLine.arguments[2]),
        let app = processes(atInstalledPath: false).first(where: { $0.processIdentifier == pid })
  else { exit(1) }
  if !app.terminate() && !app.isTerminated { exit(1) }
case "check":
  for _ in 0..<50 {
    if let app = processes().first, app.isFinishedLaunching {
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))
      if !app.isTerminated && processes().contains(app) {
        print(app.processIdentifier)
        exit(0)
      }
    }
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
  }
  exit(1)
default: exit(2)
}
