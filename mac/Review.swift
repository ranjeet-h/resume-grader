import SwiftUI
import UniformTypeIdentifiers

enum Decision: String, CaseIterable, Codable {
  case unreviewed = "Unreviewed"
  case shortlisted = "Shortlisted"
  case hold = "On hold"
  case pass = "Pass"
  var symbol: String {
    switch self {
    case .unreviewed: "circle.dashed"
    case .shortlisted: "star.fill"
    case .hold: "bookmark.fill"
    case .pass: "minus.circle"
    }
  }
  var tint: Color {
    switch self {
    case .unreviewed: .secondary
    case .shortlisted: sea
    case .hold: .orange
    case .pass: .secondary
    }
  }
}

struct Candidate: Identifiable, Codable {
  let id: UUID
  let url: URL
  var grade: Grade?
  var problem: String?
  var decision: Decision = .unreviewed
  var notes = ""
  var modified: Date?
  var name: String { url.deletingPathExtension().lastPathComponent }
  var stamp: Date? {
    try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
  }
  init(_ url: URL) {
    id = UUID()
    self.url = url
    modified = stamp
  }
}

struct Session: Codable {
  var role = ""
  var job = ""
  var entries: [Candidate] = []
  var description: String { [role, job].filter { !$0.isEmpty }.joined(separator: "\n\n") }
  static var path: URL {
    URL.applicationSupportDirectory
      .appending(path: Bundle.main.bundleIdentifier ?? "dev.resumegrader.desktop")
      .appending(path: "review.json")
  }
  func save(to path: URL) throws {
    let dir = path.deletingLastPathComponent()
    try FileManager.default.createDirectory(
      at: dir, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    try JSONEncoder().encode(self).write(to: path, options: .atomic)
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path.path)
  }
}

enum Panel: String, Identifiable {
  case settings, job, preview
  var id: String { rawValue }
}

@MainActor @Observable final class Review {
  var session = Session() {
    didSet {
      do {
        try session.save(to: storage)
        saveError = nil
      } catch { saveError = "Review could not be saved. Export your results before quitting." }
    }
  }
  var saveError: String?
  var panel: Panel?
  var selected: UUID?
  var filter: Decision?
  var search = ""
  var order = "Added"
  var active: UUID?
  var pausing = false
  var notice: String?
  var checkingKey = true
  var hasAppKey = false
  var keyError: String?
  var busy: Bool { active != nil }
  var completed: Int { session.entries.filter { $0.grade != nil }.count }
  var remaining: Int { session.entries.count - completed }
  var keySource: String {
    checkingKey
      ? "Checking key…"
      : keyError != nil
        ? "Check Settings"
        : hasAppKey ? "Key saved" : "Add API key"
  }
  var ready: Bool { keyError == nil && hasAppKey }
  var visible: [Candidate] {
    let list = session.entries.filter {
      (filter == nil || $0.decision == filter)
        && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)
          || $0.notes.localizedCaseInsensitiveContains(search))
    }
    switch order {
    case "Score": return list.sorted { ($0.grade?.score ?? -1) > ($1.grade?.score ?? -1) }
    case "Name":
      return list.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    default: return list
    }
  }
  var current: Candidate? { visible.first { $0.id == selected } ?? visible.first }

  private let storage: URL
  init(storage: URL = Session.path) {
    self.storage = storage
    if FileManager.default.fileExists(atPath: storage.path) {
      do {
        session = try JSONDecoder().decode(Session.self, from: Data(contentsOf: storage))
        selected = session.entries.first?.id
        checkFiles()
      } catch { notice = "Could not restore the previous review." }
    }
  }

  func refreshKeys() async {
    defer { checkingKey = false }
    do {
      hasAppKey = try Keys.read() != nil
      keyError = nil
    } catch { keyError = error.localizedDescription }
  }

  func checkFiles() {
    guard !busy else { return }
    for item in session.entries where item.grade != nil && item.modified != item.stamp {
      change(item.id) {
        $0.grade = nil
        $0.decision = .unreviewed
        $0.problem = "File changed or moved. Review it before grading again."
      }
    }
  }

  func change(_ id: UUID, _ update: (inout Candidate) -> Void) {
    guard let index = session.entries.firstIndex(where: { $0.id == id }) else { return }
    update(&session.entries[index])
  }

  func reset() {
    guard !busy else { return }
    session = Session()
    selected = nil
    filter = nil
    search = ""
    notice = nil
  }

  func setJob(role: String, job: String) {
    guard !busy else { return }
    var next = session
    next.role = role.trimmingCharacters(in: .whitespacesAndNewlines)
    next.job = job.trimmingCharacters(in: .whitespacesAndNewlines)
    if next.description != session.description {
      for i in next.entries.indices {
        next.entries[i].grade = nil
        next.entries[i].decision = .unreviewed
        next.entries[i].problem = nil
      }
      filter = nil
      notice = nil
    }
    session = next
  }

  func choose() {
    let picker = NSOpenPanel()
    picker.allowedContentTypes = [.pdf, UTType(filenameExtension: "txt") ?? .plainText]
    picker.allowsMultipleSelection = true
    picker.prompt = "Add resumes"
    if picker.runModal() == .OK { add(picker.urls) }
  }

  func add(_ urls: [URL]) {
    guard !busy else { return }
    var known = Set(session.entries.map(\.url))
    var items: [Candidate] = []
    for raw in urls where raw.isFileURL {
      let url = raw.standardizedFileURL
      guard ["pdf", "txt"].contains(url.pathExtension.lowercased()),
        (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
        known.insert(url).inserted
      else { continue }
      items.append(Candidate(url))
    }
    notice =
      items.count < urls.count ? "Skipped duplicate or unsupported files. Choose PDF or TXT." : nil
    guard let first = items.first else { return }
    filter = nil
    search = ""
    session.entries += items
    selected = first.id
    if session.job.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { panel = .job }
  }

  func grade(_ only: UUID? = nil) async {
    do {
      let key = try Keys.read()
      await runQueue(only) { text, job in
        try await Task.detached {
          try Reading.grade(text: text, job: job, key: key)
        }.value
      }
    } catch { notice = error.localizedDescription }
  }

  func runQueue(_ only: UUID? = nil, evaluate: (String, String) async throws -> Grade) async {
    guard !busy, !session.job.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      return
    }
    checkFiles()
    let queue = session.entries.filter { $0.grade == nil && (only == nil || $0.id == only) }
    guard !queue.isEmpty else { return }
    notice = nil
    pausing = false
    defer {
      active = nil
      pausing = false
    }
    let job = session.description
    for item in queue {
      active = item.id
      change(item.id) { $0.problem = nil }
      let text: String
      let stamp = item.stamp
      do {
        text = try await Task.detached { try Reading.extract(item.url) }.value
        guard text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 40 else {
          throw Problem(error: "Too little text to score. Try a clearer scan.")
        }
      } catch {
        change(item.id) { $0.problem = error.localizedDescription }
        if pausing { break }
        continue
      }
      if pausing { break }
      do {
        let result = try await evaluate(text, job)
        change(item.id) {
          $0.grade = result
          $0.modified = stamp
        }
      } catch {
        change(item.id) { $0.problem = error.localizedDescription }
        notice = error.localizedDescription
        return
      }
      if pausing { break }
    }
    if pausing && remaining > 0 {
      notice = "Paused. Completed results are saved."
    } else if session.entries.contains(where: { $0.problem != nil }) {
      notice = "Some files need attention. Review the marked files."
    }
  }

  func export(_ items: [Candidate]) {
    let save = NSSavePanel()
    save.allowedContentTypes = [.commaSeparatedText]
    save.nameFieldStringValue = "Resume review.csv"
    guard save.runModal() == .OK, let url = save.url else { return }
    do { try csv(items).write(to: url, atomically: true, encoding: .utf8) } catch {
      notice = error.localizedDescription
    }
  }

  func csv(_ items: [Candidate]) -> String {
    func quote(_ value: String) -> String {
      let prefix = value.trimmingCharacters(in: .whitespacesAndNewlines).first
      let safe = prefix.map { "=+-@".contains($0) } == true ? "'" + value : value
      return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
    var csv =
      "File,Decision,Score out of 100,Skills,Experience,Seniority,Domain,Must-have probability (%),Notes\n"
    for item in items {
      var values = Array(repeating: "", count: 6)
      if let g = item.grade {
        values = [
          g.score, 100 * g.skills, 100 * g.experience, 100 * g.seniority, 100 * g.domain,
          100 * g.mustHaves,
        ].map { String(format: "%.1f", $0) }
      }
      csv +=
        ([quote(item.url.lastPathComponent), item.decision.rawValue] + values + [quote(item.notes)])
        .joined(separator: ",") + "\n"
    }
    return csv
  }
}
