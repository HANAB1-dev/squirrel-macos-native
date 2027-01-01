import Foundation

// Work on one persistent domain key only, including when reading legacy full-domain backups.
let domain = CommandLine.arguments[1]
let key = "AppleLanguages"
let backup = URL(fileURLWithPath: CommandLine.arguments[2])
let marker = URL(fileURLWithPath: CommandLine.arguments[3])
let prefs = UserDefaults(suiteName: domain)!
let original = prefs.persistentDomain(forName: domain)?[key]
let files = FileManager.default

func fail(_ message: String) -> Never {
  FileHandle.standardError.write(Data((message + "\n").utf8))
  exit(1)
}

func save(_ value: [String]?) {
  if let value { prefs.set(value, forKey: key) } else { prefs.removeObject(forKey: key) }
  guard prefs.synchronize(), prefs.persistentDomain(forName: domain)?[key] as? [String] == value
  else { fail("语言设置写入失败，已保留备份。") }
}

do {
  let saved = files.fileExists(atPath: backup.path)
  let unset = files.fileExists(atPath: marker.path)
  guard !(saved && unset) else { fail("备份状态冲突，未修改偏好。") }
  switch CommandLine.arguments[4] {
  case "enable":
    if !saved && !unset {
      if let original {
        guard let languages = original as? [String] else { fail("语言设置格式异常。") }
        let data = try PropertyListSerialization.data(fromPropertyList: [key: languages], format: .xml, options: 0)
        try data.write(to: backup, options: .withoutOverwriting)
      } else {
        try Data().write(to: marker, options: .withoutOverwriting)
      }
    }
    save(["zh-Hant-HK"])
  case "disable":
    if saved {
      guard let languages = NSDictionary(contentsOf: backup)?[key] as? [String]
      else { fail("备份缺少有效语言列表，未修改偏好。") }
      save(languages)
      try files.removeItem(at: backup)
    } else if unset {
      save(nil)
      try files.removeItem(at: marker)
    } else { fail("无备份记录，未修改偏好。") }
  default: fail("未知操作")
  }
} catch { fail(error.localizedDescription) }
