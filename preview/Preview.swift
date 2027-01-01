import AppKit

// Standalone preview and multi-config test runner.
// No IMKServer, no input source registration, and zero dependency on user's ~/Library/Rime.
final class PreviewConfigStore {
  let api = rime_get_api_stdbool().pointee
  let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
    "squirrel-native-preview-" + UUID().uuidString)
  private var initialized = false

  func start() throws {
    let fm = FileManager.default
    try fm.createDirectory(
      at: dir.appendingPathComponent("build"), withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    var t = RimeTraits.rimeStructInit()
    t.setCString(dir.path, to: \.shared_data_dir)
    t.setCString(dir.path, to: \.user_data_dir)
    t.setCString(dir.path, to: \.log_dir)
    t.setCString("rime.squirrelnative.preview", to: \.app_name)
    t.min_log_level = 3
    api.setup(&t)
    api.initialize(nil)
    initialized = true
  }

  func loadYAML(_ yaml: String, into panel: SquirrelPanel) throws {
    let rawURL = dir.appendingPathComponent("squirrel.yaml")
    let builtURL = dir.appendingPathComponent("build").appendingPathComponent("squirrel.yaml")
    try yaml.write(to: rawURL, atomically: true, encoding: .utf8)
    try yaml.write(to: builtURL, atomically: true, encoding: .utf8)
    let config = SquirrelConfig()
    guard config.openBaseConfig() else { throw Failure("无法加载预览配置 squirrel.yaml") }
    panel.load(config: config, forDarkMode: false)
    panel.load(config: config, forDarkMode: true)
    config.close()
  }

  func stop() {
    if initialized {
      api.finalize()
      initialized = false
    }
    try? FileManager.default.removeItem(at: dir)
  }

  static func makeYAML(
    layout: String = "linear",
    colorScheme: String = "native",
    colorSchemeDark: String = "native",
    nativeCapsule: Bool = true,
    nativeTranslucency: Bool = true,
    followSystemAccent: Bool? = nil,
    customHighlight: String = "0xF67834"
  ) -> String {
    var lines = [
      "style:",
      "  candidate_list_layout: \(layout)",
      "  inline_preedit: true",
      "  candidate_format: \"[label] [candidate] [comment]\"",
      "  color_scheme: \(colorScheme)",
      "  color_scheme_dark: \(colorSchemeDark)",
      "  native_capsule: \(nativeCapsule ? "true" : "false")",
      "  native_translucency: \(nativeTranslucency ? "true" : "false")",
      "  corner_radius: 15",
      "  hilited_corner_radius: 16",
      "  border_width: -7",
      "  border_height: -12",
      "  label_font_point: 10",
    ]
    if let followSystemAccent {
      lines.append("  follow_system_accent: \(followSystemAccent ? "true" : "false")")
    }
    lines += [
      "preset_color_schemes:",
      "  macos_light:",
      "    name: macOS Light",
      "    color_space: display_p3",
      "    back_color: 0xF6F6F6",
      "    candidate_text_color: 0x262626",
      "    label_color: 0x808080",
      "    comment_text_color: 0x808080",
      "    hilited_candidate_back_color: \(customHighlight)",
      "    hilited_candidate_text_color: 0xFFFFFF",
      "    hilited_candidate_label_color: 0xFFFFFF",
      "    hilited_comment_text_color: 0xFFFFFF",
    ]
    return lines.joined(separator: "\n") + "\n"
  }
}

final class MockLexicon {
  static let entries: [String: (preedit: String, words: [String])] = [
    "nihao": ("ni hao", [
      "你好", "👋", "拟好", "你", "尼", "泥", "逆", "匿", "腻",
      "你好吗", "你好呀", "你号", "拟定", "尼龙", "泥土", "逆风", "匿名", "腻烦",
    ]),
    "yuansheng": ("yuan sheng", [
      "原生", "原声", "远胜", "怨声", "猿声", "原", "远", "圆", "源",
      "原生态", "原生感", "远景", "源代码", "圆满", "缘分", "原理", "原则", "原本",
    ]),
    "shurulan": ("shu ru lan", [
      "输入栏", "输入", "书", "📖", "📚", "数", "术", "树", "述",
      "输入法", "输入框", "书写", "数据", "数字", "树木", "熟练", "枢纽", "舒适",
    ]),
    "pinyin": ("pin yin", [
      "拼音", "拼", "品", "频", "贫", "聘", "屏", "平", "评",
      "拼音输入", "品质", "频率", "屏幕", "平稳", "评价", "拼写", "拼图", "品味",
    ]),
    "github": ("github", ["GitHub", "GitHub Pages", "GitHub Actions", "GitHub Copilot",
      "GitHub Copilot X", "GitHub Codespaces", "GitHub Copilot CLI"]),
    "rime": ("rime", [
      "Rime", "鼠须管", "Squirrel", "中州韵", "雾凇", "胶囊", "原生", "候选", "输入",
      "macOS", "Swift", "AppKit", "GPL", "GitHub",
    ]),
  ]

  var pageSize: Int = 7
  var page: Int = 0
  var preedit: String = ""
  private var pool: [String] = []

  var words: [String] {
    guard !pool.isEmpty else { return [] }
    let start = page * pageSize
    guard start < pool.count else { return [] }
    return Array(pool[start..<min(pool.count, start + pageSize)])
  }

  var notes: [String] { words.map { _ in "" } }
  var last: Bool { (page + 1) * pageSize >= pool.count }

  func type(_ raw: String) {
    let key = raw.lowercased()
    page = 0
    if key.isEmpty {
      preedit = ""
      pool = []
      return
    }
    if let exact = Self.entries[key] {
      preedit = exact.preedit
      pool = exact.words
      return
    }
    if let prefix = Self.entries.first(where: { $0.key.hasPrefix(key) })?.value {
      preedit = key
      pool = prefix.words
      return
    }
    preedit = key
    pool = [key, "候选", "示例", "胶囊", "毛玻璃", "原生", "输入", "预览", "测试", "翻页", "外观", "简洁"]
  }

  func flip(_ backward: Bool) {
    if backward, page > 0 {
      page -= 1
    } else if !backward, !last {
      page += 1
    }
  }
}

struct Failure: LocalizedError {
  let errorDescription: String?
  init(_ text: String) { errorDescription = text }
}

final class SquirrelInputController {
  var onPick: (Int) -> Void = { _ in }
  var onPage: (Bool) -> Void = { _ in }
  func moveCaret(forward: Bool) -> Bool { false }
  func selectCandidate(_ index: Int) -> Bool {
    onPick(index)
    return true
  }
  func page(up: Bool) -> Bool {
    onPage(up)
    return true
  }
}

final class Presentation {
  let store = PreviewConfigStore()
  let engine = MockLexicon()
  let panel = SquirrelPanel(position: NSRect(x: 120, y: 520, width: 1, height: 20))
  let adapter = SquirrelInputController()

  var view: SquirrelView { panel.contentView!.subviews.compactMap { $0 as? SquirrelView }.first! }
  var visualEffect: NSVisualEffectView {
    panel.contentView!.subviews.compactMap { $0 as? NSVisualEffectView }.first!
  }

  func start() throws {
    try store.start()
    try store.loadYAML(PreviewConfigStore.makeYAML(), into: panel)
    panel.inputController = adapter
    panel.level = .normal
    panel.hidesOnDeactivate = true
  }

  func show(_ index: Int = 0, fixture: [String]? = nil) {
    let words = fixture ?? engine.words
    let notes = fixture == nil ? engine.notes : words.map { _ in "" }
    panel.update(
      preedit: "", selRange: .empty, caretPos: 0, candidates: words, comments: notes,
      labels: [], highlighted: index, page: engine.page, lastPage: engine.last, update: true)
  }

  // Exercise the shipped engine without accessing a personal scheme or lexicon.
  func testPaging() throws {
    let api = store.api
    let words = (1...16).map { String(format: "Candidate %02d", $0) }
    let schema = """
    schema: {schema_id: capsule_test, name: CapsuleTest, version: "1"}
    menu: {page_size: 7}
    engine:
      processors: [key_binder, selector, punctuator, express_editor]
      segmentors: [punct_segmentor, fallback_segmentor]
      translators: [punct_translator]
    key_binder:
      bindings:
        - {accept: comma, send: Page_Up, when: has_menu}
        - {accept: period, send: Page_Down, when: has_menu}
        - {accept: "Control+n", send: Page_Down, when: composing}
        - {accept: minus, send: Page_Up, when: has_menu}
        - {accept: minus, send: Left, when: has_menu}
        - {accept: equal, send: Right, when: has_menu}
        - {accept: bracketleft, send: Page_Up, when: paging}
    selector:
      linear:
        bindings: {Down: noop, Tab: next_page}
    punctuator:
      half_shape:
        "/": [\(words.map { "\"" + $0 + "\"" }.joined(separator: ", "))]
    """
    try schema.write(to: store.dir.appendingPathComponent("build/capsule_test.schema.yaml"),
                     atomically: true, encoding: .utf8)
    let session = api.create_session()
    guard session != 0 else { throw Failure("测试会话创建失败") }
    defer { _ = api.destroy_session(session) }
    let config = SquirrelConfig()
    guard api.select_schema(session, "capsule_test"), config.open(schemaID: "capsule_test", baseConfig: nil)
      else { throw Failure("隔离方案加载失败") }
    let bindings = CapsuleBindings(config: config)
    func direction(_ key: Int32, _ mask: UInt32 = 0) -> CapsuleDirection? {
      bindings.direction(UInt32(key), mask)
    }
    guard direction(XK_minus) == nil, direction(XK_equal) == nil,
          direction(XK_comma) == .previous, direction(XK_period) == .next,
          direction(XK_n, kControlMask.rawValue) == .next, direction(XK_n) == nil,
          direction(XK_bracketleft) == nil,
          bindings.direction(UInt32(XK_bracketleft), 0, paging: true) == .previous,
          direction(XK_Down) == nil, direction(XK_Tab) == .next,
          direction(XK_Page_Up) == .previous, direction(XK_Page_Down) == .next
    else { throw Failure("自定义绑定或覆盖优先级异常") }
    api.set_option(session, "_linear", true)
    guard api.process_key(session, XK_slash, 0) else { throw Failure("测试候选未生成") }
    func current() throws -> (page: Int, row: CapsuleRow) {
      var ctx = RimeContext_stdbool.rimeStructInit()
      guard api.get_context(session, &ctx) else { throw Failure("测试上下文读取失败") }
      defer { _ = api.free_context(&ctx) }
      let menu = ctx.menu
      let entries = (0..<Int(menu.num_candidates)).map { String(cString: menu.candidates[$0].text) }
      show(Int(menu.highlighted_candidate_index), fixture: entries)
      guard let row = view.capsule else { throw Failure("真实引擎候选栏为空") }
      return (Int(menu.page_no), row)
    }
    for mouse in [false, true] {
      for key in [XK_period, XK_comma] {
        guard let action = direction(key) else { throw Failure("翻页键丢失") }
        var seen = [String]()
        for _ in 0..<words.count {
          let origin = try current()
          guard origin.page == 2 || origin.row.groupCount > 1 else { throw Failure("未触发分组") }
          let group = origin.row.cells.map { $0.word }
          if action.up { seen.insert(contentsOf: group, at: 0) } else { seen += group }
          if seen.count >= words.count { break }
          guard action.navigate(origin: origin, api: api, session: session, advance: {
            mouse ? api.change_page(session, action.up) : api.process_key(session, key, 0)
          }) else { throw Failure("跨页失败") }
        }
        guard seen == words else { throw Failure("跨页候选丢失或重复：\(seen)") }
      }
    }
    // Select by the original number on the second group, not a local offset.
    while !(try current()).row.cells.contains(where: { $0.source == 5 }) {
      let origin = try current()
      guard let next = origin.row.next, next <= 5,
            api.highlight_candidate_on_current_page(session, next)
        else { throw Failure("第六项不可达") }
    }
    guard api.process_key(session, XK_6, 0) else { throw Failure("数字键未处理") }
    var commit = RimeCommit.rimeStructInit()
    guard api.get_commit(session, &commit) else { throw Failure("数字键未上屏") }
    let text = commit.text.map { String(cString: $0) }
    _ = api.free_commit(&commit)
    guard text == words[5] else { throw Failure("数字键与候选序号不一致") }

    let standard = """
    schema: {schema_id: capsule_default, name: CapsuleDefault, version: "1"}
    engine: {processors: [key_binder, selector]}
    key_binder:
      bindings:
        - {accept: minus, send: Page_Up, when: has_menu}
        - {accept: equal, send: Page_Down, when: has_menu}
    """
    try standard.write(to: store.dir.appendingPathComponent("build/capsule_default.schema.yaml"),
                       atomically: true, encoding: .utf8)
    let other = SquirrelConfig()
    guard other.open(schemaID: "capsule_default", baseConfig: nil) else { throw Failure("默认翻页方案加载失败") }
    let defaults = CapsuleBindings(config: other)
    guard defaults.direction(UInt32(XK_minus), 0) == .previous,
          defaults.direction(UInt32(XK_equal), 0) == .next,
          defaults.direction(UInt32(XK_period), 0) == nil,
          defaults.direction(UInt32(XK_equal), kShiftMask.rawValue) == nil
      else { throw Failure("默认翻页键或方案隔离异常") }
    print("PASS default bindings, schema isolation and original digit selection")
    print("PASS real librime: 7+7+2, forward/backward, scroll, remapped and conditional keys")
  }

  func test(_ out: URL) throws {
    let endpoint = URL(string: "https://api.github.com/repos/rime/squirrel/releases/latest")!
    func parse(_ json: String, status: Int = 200) -> String? {
      let response = HTTPURLResponse(url: endpoint, statusCode: status, httpVersion: nil, headerFields: nil)!
      return try? UpstreamRelease.parse(Data(json.utf8), response: response)
    }
    let release = #"{"tag_name":"v1.10.2"}"#
    guard parse(release) == "1.10.2", parse(#"{"tag_name":"1.1.2"}"#) == "1.1.2",
          parse(release, status: 403) == nil, parse("invalid") == nil,
          parse(#"{"tag_name":"v1.2-beta"}"#) == nil, parse("{}") == nil,
          UpstreamRelease.isNewer("1.10.2", than: "1.2.3"),
          !UpstreamRelease.isNewer("1.1.2", than: "1.1.2"),
          !UpstreamRelease.isNewer("1.1.1", than: "1.1.2")
    else { throw Failure("官方更新响应解析或版本比较失败") }
    print("PASS offline upstream release checks")

    for hex in [0xFF9500, 0x34C759, 0x007AFF, 0x000000, 0xFFFFFF, 0x777777, 0x5856D6] {
      let color = NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                          blue: CGFloat(hex & 255) / 255, alpha: 1)
      let pair = SquirrelTheme.CapsuleStyle.accentPair(color)
      let a = SquirrelTheme.CapsuleStyle.luminance(pair.fill.usingColorSpace(.sRGB)!)
      let b = SquirrelTheme.CapsuleStyle.luminance(pair.text.usingColorSpace(.sRGB)!)
      guard (max(a,b) + 0.05) / (min(a,b) + 0.05) >= 4.5,
            hex != 0x007AFF || pair.text == .white,
            ![0xFF9500, 0x34C759].contains(hex) || pair.text == .black
      else { throw Failure("强调色对比度异常 \(hex)") }
    }
    print("PASS accent contrast >= 4.5:1")

    // 1. Horizontal native capsule across 5 / 7 / 9 candidates in light & dark modes
    try store.loadYAML(PreviewConfigStore.makeYAML(), into: panel)
    for pageSize in [5, 7, 9] {
      engine.pageSize = pageSize
      for dark in [false, true] {
        NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        for code in ["nihao", "yuansheng", "shurulan"] {
          engine.type(code)
          guard engine.words.count == pageSize else { throw Failure("候选数量不符: \(pageSize)") }
          // Narrow displays may split even nine short candidates across groups.
          var groups = [[Int]]()
          for idx in engine.words.indices {
            show(idx)
            guard let row = view.capsule, row.size.height == 29, row.size.width <= 500,
              row.cells.first(where: { $0.source == idx })?.rect.height == 24,
              panel.frame.size == row.size, view.hilightedIndex == idx
            else { throw Failure("胶囊尺寸或选中项不符 (\(code), pageSize=\(pageSize), index=\(idx))") }
            let indices = row.cells.map { $0.source }
            if row.groupIndex == groups.count { groups.append(indices) }
            guard groups.indices.contains(row.groupIndex), groups[row.groupIndex] == indices,
                  row.groupCount >= groups.count,
                  idx != pageSize - 1 || groups.count == row.groupCount
            else { throw Failure("分组随高亮位置变化") }
            guard row.style.background.alphaComponent < 1.0 else {
              throw Failure("微透明底色未生效")
            }
            guard !visualEffect.isHidden, visualEffect.material == .popover else {
              throw Failure("底层毛玻璃未生效")
            }
            guard row.style.selection == .controlAccentColor else {
              throw Failure("native 模式高亮未跟随系统强调色")
            }
            for cell in row.cells {
              let xy = CGPoint(x: cell.rect.midX, y: cell.rect.midY)
              guard view.click(at: xy).0 == cell.source, view.click(at: cell.rect.origin).0 == nil else {
                throw Failure("点击区域异常")
              }
            }
            if pageSize == 7 && code == "nihao" && idx == 0 {
              try snapshot(
                row: row,
                url: out.appendingPathComponent("nihao-\(dark ? "dark" : "light")-0.png"))
            }
          }
          guard groups.flatMap({ $0 }) == Array(engine.words.indices) else {
            throw Failure("候选分组丢失、乱序或重复")
          }
        }
        engine.type("nihao")
        let first = engine.words
        engine.flip(false)
        show()
        guard engine.page == 1, first != engine.words else { throw Failure("下翻页失败") }
        engine.flip(true)
        show()
        guard engine.page == 0, first == engine.words else { throw Failure("上翻页失败") }
      }
    }
    print("PASS horizontal capsule (pageSize 5/7/9, light/dark, translucency, accent, paging)")

    try testPaging()

    // 2. Mixed CJK/Emoji/English and long multiline capsules
    engine.pageSize = 7
    for dark in [false, true] {
      NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
      show(2, fixture: ["书", "👋", "iPhone 16", "Mac", "OpenAI", "中英文", "ABC"])
      guard let mixed = view.capsule else { throw Failure("中英混排失败") }
      try snapshot(row: mixed, url: out.appendingPathComponent("mixed-\(dark ? "dark" : "light").png"))
      engine.type("github")
      let mode = dark ? "dark" : "light"
      var target: Int? = 0
      var seen = [Int]()
      while let focus = target {
        show(focus)
        guard let row = view.capsule, row.size.height == 29, row.size.width <= 500,
              row.groupCount >= 2, row.cells.first?.source == focus else { throw Failure("分页异常") }
        for cell in row.cells {
          guard cell.label == String(cell.source + 1), cell.word == engine.words[cell.source],
                view.click(at: CGPoint(x: cell.rect.midX, y: cell.rect.midY)).0 == cell.source
          else { throw Failure("页内序号或命中异常") }
          seen.append(cell.source)
        }
        try snapshot(row: row, url: out.appendingPathComponent("github-\(mode)-\(row.groupIndex+1).png"))
        target = row.next
      }
      guard seen == Array(0..<7) else { throw Failure("翻页丢词") }
      show(5)
      guard let six = view.capsule, six.previous != nil else { throw Failure("反向翻页异常") }
      try snapshot(row: six, url: out.appendingPathComponent("six-\(mode).png"))
      show(0, fixture: [Trial.sentence])
      guard let long = view.capsule, long.size.height > 29,
            long.cells.dropFirst().allSatisfy({ $0.label.isEmpty && $0.source == 0 })
        else { throw Failure("长句异常") }
      try snapshot(row: long, url: out.appendingPathComponent("sentence-\(mode).png"))
      show()
      guard view.capsule != nil, view.textView.isHidden else { throw Failure("恢复单行失败") }
    }
    print("PASS mixed, adaptive pages, hit testing and multiline capsules")

    // 3. Official default stacked/vertical layout (5 & 7 candidates)
    try store.loadYAML(PreviewConfigStore.makeYAML(layout: "stacked"), into: panel)
    NSApp.appearance = NSAppearance(named: .aqua)
    for pageSize in [5, 7] {
      engine.pageSize = pageSize
      engine.type("nihao")
      show(0)
      guard view.capsule == nil, !view.textView.isHidden else {
        throw Failure("默认竖排模式不应进入胶囊路径")
      }
    }
    print("PASS official stacked layout compatibility (5/7)")

    // 4. Explicit config switches: native_capsule, native_translucency, follow_system_accent, accent keyword
    engine.pageSize = 7
    engine.type("nihao")
    try store.loadYAML(PreviewConfigStore.makeYAML(nativeCapsule: false), into: panel)
    show(0)
    guard view.capsule == nil, !view.textView.isHidden else {
      throw Failure("native_capsule: false 未生效")
    }

    try store.loadYAML(PreviewConfigStore.makeYAML(nativeTranslucency: false), into: panel)
    show(0)
    guard let opaqueRow = view.capsule, opaqueRow.style.background.alphaComponent == 1.0,
      visualEffect.isHidden
    else { throw Failure("native_translucency: false 未生效") }

    try store.loadYAML(
      PreviewConfigStore.makeYAML(
        colorScheme: "macos_light", followSystemAccent: false, customHighlight: "0xF67834"),
      into: panel)
    show(0)
    guard let fixedRow = view.capsule, fixedRow.style.selection != .controlAccentColor else {
      throw Failure("follow_system_accent: false 未保留固定配色")
    }

    try store.loadYAML(
      PreviewConfigStore.makeYAML(
        colorScheme: "macos_light", followSystemAccent: true, customHighlight: "0xF67834"),
      into: panel)
    show(0)
    guard let forcedAccentRow = view.capsule, forcedAccentRow.style.selection == .controlAccentColor
    else { throw Failure("follow_system_accent: true 未覆盖自定义高亮色") }

    try store.loadYAML(
      PreviewConfigStore.makeYAML(
        colorScheme: "macos_light", followSystemAccent: nil, customHighlight: "accent"),
      into: panel)
    show(0)
    guard let keywordAccentRow = view.capsule,
      keywordAccentRow.style.selection == .controlAccentColor
    else { throw Failure("hilited_candidate_back_color: accent 未生效") }
    let overrides = PreviewConfigStore.makeYAML(
      colorScheme: "macos_light", colorSchemeDark: "macos_light", nativeCapsule: false,
      nativeTranslucency: true, followSystemAccent: true)
      + "    native_capsule: true\n    native_translucency: false\n    follow_system_accent: false\n"
    try store.loadYAML(overrides, into: panel)
    show(0)
    guard let overridden = view.capsule, visualEffect.isHidden,
          overridden.style.selection != .controlAccentColor,
          overridden.style.highlight.text == overridden.style.selectionText
    else { throw Failure("单配色开关未覆盖全局设置") }
    print("PASS explicit config toggles (native_capsule, native_translucency, follow_system_accent, accent)")

    // 5. Mouse hover & click + Preview window UI smoke test
    try store.loadYAML(PreviewConfigStore.makeYAML(), into: panel)
    NSApp.appearance = NSAppearance(named: .aqua)
    engine.pageSize = 7
    engine.type("nihao")
    show()
    var picked = -1
    adapter.onPick = { picked = $0 }
    for i in [0, 3, 6] {
      let r = view.capsule!.cells[i].rect
      let point = view.convert(NSPoint(x: r.midX, y: r.midY), to: nil)
      for kind: NSEvent.EventType in [.mouseMoved, .leftMouseDown, .leftMouseUp] {
        let e = NSEvent.mouseEvent(
          with: kind, location: point, modifierFlags: [], timestamp: 0,
          windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        )!
        panel.sendEvent(e)
        guard view.hilightedIndex == i else { throw Failure("悬停高亮异常") }
      }
      guard picked == i else { throw Failure("点击回调异常") }
    }
    print("PASS hover and mouseDown/mouseUp")

    let trial = Trial(model: self)
    trial.applicationDidFinishLaunching(
      Notification(name: NSApplication.didFinishLaunchingNotification))
    trial.window.contentView!.layoutSubtreeIfNeeded()
    guard trial.words.first == "GitHub", trial.next.isEnabled else { throw Failure("GitHub 初始页错误") }
    trial.flip(false)
    guard trial.previous.isEnabled, trial.selection > 0 else { throw Failure("预览翻页失败") }
    trial.flip(true)
    guard trial.selection == 0 else { throw Failure("预览返回失败") }
    for s in "yuansheng" {
      let event = NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: trial.window.windowNumber, context: nil, characters: String(s),
        charactersIgnoringModifiers: String(s), isARepeat: false, keyCode: 0)!
      trial.window.sendEvent(event)
    }
    guard trial.words.first == "原生" else { throw Failure("预览键入异常") }
    trial.pick(0)
    trial.light.selectedSegment = 1
    trial.changeTheme()
    guard view.isDark else { throw Failure("深色切换异常") }
    trial.light.selectedSegment = 0
    trial.changeTheme()
    let root = trial.window.contentView!
    root.displayIfNeeded()
    if let rep = root.bitmapImageRepForCachingDisplay(in: root.bounds) {
      root.cacheDisplay(in: root.bounds, to: rep)
      try rep.representation(using: .png, properties: [:])!.write(
        to: out.appendingPathComponent("window.png"))
    }
    panel.hide()
    print("PASS preview window")
  }

  func snapshot(row: CapsuleRow, url: URL) throws {
    let w = Int(row.size.width * 2)
    let h = Int(row.size.height * 2)
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = row.size
    let ctx = NSGraphicsContext(bitmapImageRep: bitmap)!.cgContext
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
    ctx.translateBy(x: 0, y: row.size.height)
    ctx.scaleBy(x: 1, y: -1)
    view.draw(CGRect(origin: .zero, size: row.size))
    NSGraphicsContext.restoreGraphicsState()
    try bitmap.representation(using: .png, properties: [:])!.write(to: url)
  }
}

final class TrialWindow: NSWindow {
  var keyboard: (NSEvent) -> Bool = { _ in false }
  override func sendEvent(_ event: NSEvent) {
    if event.type == .keyDown && keyboard(event) { return }
    super.sendEvent(event)
  }
}

final class Trial: NSObject, NSWindowDelegate, NSApplicationDelegate {
  let model: Presentation
  let window = TrialWindow(
    contentRect: NSRect(x: 0, y: 0, width: 820, height: 410),
    styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
  let input = NSTextField(labelWithString: "")
  let status = NSTextField(labelWithString: "")
  let light = NSSegmentedControl(
    labels: ["浅色", "深色"], trackingMode: .selectOne, target: nil, action: nil)
  let countControl = NSSegmentedControl(
    labels: ["5 词", "7 词", "9 词"], trackingMode: .selectOne, target: nil, action: nil)
  let capsuleToggle = NSButton(checkboxWithTitle: "原生胶囊", target: nil, action: nil)
  let blurToggle = NSButton(checkboxWithTitle: "微透明毛玻璃", target: nil, action: nil)
  let accentToggle = NSButton(checkboxWithTitle: "跟随系统强调色", target: nil, action: nil)
  let previous = NSButton(title: "上一页", target: nil, action: nil)
  let next = NSButton(title: "下一页", target: nil, action: nil)
  static let sentence = "我们可以用 GitHub Actions 自动构建项目，在每次提交之后运行测试，并把检查结果显示在合并请求中。"
  var raw = "github", selection = 0, replaceNext = true
  var fixture: [String]?
  var engine: MockLexicon { model.engine }

  init(model: Presentation) {
    self.model = model
    super.init()
  }

  func label(
    _ title: String, _ size: CGFloat, _ weight: NSFont.Weight, _ x: CGFloat, _ y: CGFloat,
    _ width: CGFloat, _ secondary: Bool = false
  ) {
    let field = NSTextField(labelWithString: title)
    field.font = .systemFont(ofSize: size, weight: weight)
    field.textColor = secondary ? .secondaryLabelColor : .labelColor
    field.frame = NSRect(x: x, y: y, width: width, height: ceil(size * 1.55))
    window.contentView!.addSubview(field)
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    window.title = "Squirrel Native  ·  候选栏独立预览"
    window.isReleasedWhenClosed = false
    window.delegate = self
    window.center()
    let root = window.contentView!
    root.wantsLayer = true
    if let path = Bundle.main.path(forResource: "rime", ofType: "pdf"),
      let icon = NSImage(contentsOfFile: path)
    {
      icon.isTemplate = true
      let image = NSImageView(frame: NSRect(x: 31, y: 360, width: 22, height: 16))
      image.image = icon
      image.contentTintColor = .labelColor
      image.toolTip = "定制版菜单图标预览"
      root.addSubview(image)
    }
    label("Squirrel Native 预览", 22, .semibold, 61, 349, 360)
    label("内置独立词表与配置，不读取本机 Rime 配置或个人词库。", 13, .regular, 29, 325, 480, true)

    light.selectedSegment =
      NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? 1 : 0
    light.target = self
    light.action = #selector(changeTheme)
    light.frame = NSRect(x: 668, y: 349, width: 122, height: 30)
    root.addSubview(light)

    countControl.selectedSegment = 1
    countControl.target = self
    countControl.action = #selector(changePageSize)
    countControl.frame = NSRect(x: 510, y: 349, width: 148, height: 30)
    root.addSubview(countControl)

    for (i, text) in ["你好", "原生", "输入栏", "中英混排", "长句换行", "GitHub"].enumerated() {
      let b = NSButton(title: text, target: self, action: #selector(sample(_:)))
      b.bezelStyle = .rounded
      b.tag = i
      b.frame = NSRect(x: 23 + i * 95, y: 277, width: 94, height: 34)
      root.addSubview(b)
    }

    for (i, toggle) in [capsuleToggle, blurToggle, accentToggle].enumerated() {
      toggle.state = .on
      toggle.target = self
      toggle.action = #selector(reloadOptions)
      toggle.frame = NSRect(x: 30 + i * 136, y: 244, width: 132, height: 22)
      root.addSubview(toggle)
    }

    input.frame = NSRect(x: 30, y: 192, width: 760, height: 36)
    input.lineBreakMode = .byTruncatingTail
    root.addSubview(input)

    let backdrop = NSView(frame: NSRect(x: 30, y: 102, width: 760, height: 80))
    backdrop.wantsLayer = true
    let gradient = CAGradientLayer()
    gradient.frame = backdrop.bounds
    gradient.cornerRadius = 12
    gradient.startPoint = CGPoint(x: 0, y: 0.5)
    gradient.endPoint = CGPoint(x: 1, y: 0.5)
    gradient.colors = [
      NSColor.systemBlue.withAlphaComponent(0.18).cgColor,
      NSColor.systemPurple.withAlphaComponent(0.16).cgColor,
      NSColor.systemTeal.withAlphaComponent(0.18).cgColor,
    ]
    backdrop.layer?.addSublayer(gradient)
    root.addSubview(backdrop)

    let divider = NSBox()
    divider.boxType = .separator
    divider.frame = NSRect(x: 30, y: 85, width: 760, height: 1)
    root.addSubview(divider)

    status.frame = NSRect(x: 30, y: 48, width: 550, height: 24)
    status.font = .systemFont(ofSize: 14, weight: .medium)
    root.addSubview(status)

    for (i, b) in [previous, next].enumerated() {
      b.bezelStyle = .rounded
      b.target = self
      b.action = #selector(pageButton(_:))
      b.tag = i
      b.frame = NSRect(x: 615 + i * 90, y: 40, width: 88, height: 34)
      root.addSubview(b)
    }

    label(
      "直接键入拼音或点选示例  ·  ← → 移动高亮  ·  1–9 选词  ·  − / = 翻页  ·  Esc 清空",
      12, .regular, 30, 19, 760, true)

    window.keyboard = { [weak self] event in self?.key(event) ?? false }
    model.adapter.onPage = { [weak self] back in self?.flip(back) }
    model.adapter.onPick = { [weak self] i in self?.pick(i) }
    NSApp.appearance = NSAppearance(named: light.selectedSegment == 1 ? .darkAqua : .aqua)
    if !CommandLine.arguments.contains("--test") {
      window.makeKeyAndOrderFront(nil)
      window.addChildWindow(model.panel, ordered: .above)
      NSApp.activate(ignoringOtherApps: true)
    }
    model.panel.collectionBehavior = [.transient, .ignoresCycle]
    load()
  }

  func load() {
    selection = 0
    fixture = nil
    engine.type(raw)
    redraw()
  }

  @objc func sample(_ sender: NSButton) {
    replaceNext = true
    selection = 0
    if sender.tag == 5 { raw = "github"; load() } else if sender.tag < 3 {
      raw = ["nihao", "yuansheng", "shurulan"][sender.tag]
      load()
    } else {
      raw = ""
      fixture =
        sender.tag == 3
        ? ["苹果", "👋", "iPhone 16", "Mac", "OpenAI", "中英文", "ABC"]
        : [Self.sentence]
      redraw()
    }
  }

  @objc func changeTheme() {
    NSApp.appearance = NSAppearance(named: light.selectedSegment == 1 ? .darkAqua : .aqua)
    redraw()
  }

  @objc func changePageSize() {
    engine.pageSize = [5, 7, 9][countControl.selectedSegment]
    engine.page = 0
    selection = 0
    redraw()
  }

  @objc func reloadOptions() {
    let yaml = PreviewConfigStore.makeYAML(
      nativeCapsule: capsuleToggle.state == .on,
      nativeTranslucency: blurToggle.state == .on,
      followSystemAccent: accentToggle.state == .on)
    try? model.store.loadYAML(yaml, into: model.panel)
    redraw()
  }

  @objc func pageButton(_ sender: NSButton) { flip(sender.tag == 0) }

  func flip(_ back: Bool) {
    let direction: CapsuleDirection = back ? .previous : .next
    if let row = model.view.capsule, let target = direction.adjacent(in: row) {
      selection = target
      redraw()
      return
    }
    guard fixture == nil, back ? engine.page > 0 : !engine.last else { return }
    engine.flip(back)
    selection = direction.entry(count: words.count) ?? 0
    redraw()
  }

  var words: [String] { fixture ?? engine.words }

  func pick(_ n: Int) {
    guard words.indices.contains(n) else { return }
    selection = n
    replaceNext = true
    redraw()
    status.stringValue = "已选  " + words[n] + "    ·    继续输入可试用其他拼音"
  }

  func redraw() {
    let composition = fixture != nil ? "排版示例" : (engine.preedit.isEmpty ? raw : engine.preedit)
    let empty = composition.isEmpty
    input.attributedStringValue = NSAttributedString(
      string: empty ? "请输入拼音" : composition,
      attributes: [
        .font: NSFont.systemFont(ofSize: 22),
        .foregroundColor: empty ? NSColor.placeholderTextColor : NSColor.labelColor,
        .underlineStyle: empty ? 0 : NSUnderlineStyle.single.rawValue,
        .underlineColor: NSColor.controlAccentColor,
      ])
    previous.isEnabled = fixture == nil && engine.page > 0
    next.isEnabled = fixture == nil && !engine.last
    if words.isEmpty {
      model.panel.hide()
      status.stringValue = "等待输入"
      return
    }
    model.panel.position = window.convertToScreen(NSRect(x: 31, y: 193, width: 1, height: 30))
    model.show(selection, fixture: fixture)
    if let row = model.view.capsule {
      previous.isEnabled = previous.isEnabled || row.previous != nil
      next.isEnabled = next.isEnabled || row.next != nil
      if row.groupCount > 1 {
        status.stringValue = "第 \(row.groupIndex + 1) / \(row.groupCount) 组   ·   使用 − / = 翻页，按显示的序号选词"
        return
      }
    }
    status.stringValue =
      fixture != nil ? "排版示例    ·    使用固定候选词测试" : "第 \(engine.page + 1) 页    ·    \(words.count) 个候选词"
  }

  func key(_ e: NSEvent) -> Bool {
    let text = e.charactersIgnoringModifiers?.lowercased() ?? ""
    if e.modifierFlags.contains(.command) {
      if text == "w" || text == "q" {
        window.performClose(nil)
        return true
      }
      return false
    }
    switch e.keyCode {
    case 123, 124:
      if !words.isEmpty {
        selection = (selection + words.count + (e.keyCode == 123 ? -1 : 1)) % words.count
        redraw()
      }
    case 53:
      raw = ""
      replaceNext = false
      load()
    case 51:
      if !raw.isEmpty { raw.removeLast() }
      replaceNext = false
      load()
    case 36, 49: pick(selection)
    case 116: flip(true)
    case 121: flip(false)
    default:
      if let n = Int(text), (1...9).contains(n), n <= words.count {
        pick(n - 1)
      } else if text == "-" || text == "=" {
        flip(text == "-")
      } else if text.count == 1, "abcdefghijklmnopqrstuvwxyz'".contains(text) {
        if replaceNext {
          raw = ""
          replaceNext = false
        }
        if raw.count < 48 {
          raw += text
          load()
        }
      } else {
        return false
      }
    }
    return true
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }
  func windowWillClose(_ notification: Notification) {
    model.panel.hide()
    NSApp.terminate(nil)
  }
  func applicationWillTerminate(_ notification: Notification) { model.store.stop() }
}

@main struct Preview {
  static func main() {
    let app = NSApplication.shared
    let model = Presentation()
    do {
      try model.start()
      if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--test" {
        try model.test(URL(fileURLWithPath: CommandLine.arguments[2]))
      } else {
        let trial = Trial(model: model)
        app.setActivationPolicy(.regular)
        app.delegate = trial
        withExtendedLifetime(trial) { app.run() }
      }
      model.store.stop()
    } catch {
      print("ERROR", error.localizedDescription)
      model.store.stop()
      exit(1)
    }
  }
}
