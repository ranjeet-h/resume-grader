import AppKit
import PDFKit
import Vision

struct Grade: Codable {
  let score, skills, experience, seniority, domain, mustHaves: Double
  let cached: Bool
}

struct Problem: LocalizedError, Decodable {
  let error: String
  var errorDescription: String? { error }
}

enum Reading {
  static func extract(_ url: URL) throws -> String {
    if url.pathExtension.lowercased() == "txt" {
      return try String(contentsOf: url, encoding: .utf8)
    }
    guard let pdf = PDFDocument(url: url), !pdf.isLocked, pdf.pageCount > 0 else {
      throw Problem(error: "Choose an unlocked, readable PDF.")
    }
    return try (0..<pdf.pageCount).map { i in
      try autoreleasepool {
        guard let page = pdf.page(at: i) else {
          throw Problem(error: "Could not open page \(i + 1).")
        }
        let embedded = page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if embedded.count >= 40 { return embedded }
        let size = page.bounds(for: .cropBox).size
        let scale = 2400 / max(1, max(size.width, size.height))
        let thumbnail = page.thumbnail(
          of: CGSize(
            width: size.width * scale,
            height: size.height * scale), for: .cropBox)
        guard let image = thumbnail.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
          throw Problem(error: "Could not render page \(i + 1).")
        }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        try VNImageRequestHandler(cgImage: image).perform([request])
        let scanned =
          request.results?.compactMap { $0.topCandidates(1).first?.string }
          .joined(separator: "\n") ?? ""
        if embedded.isEmpty && scanned.isEmpty {
          throw Problem(
            error: "Page \(i + 1) is blank or unreadable. Remove blank pages or use a clearer scan."
          )
        }
        return scanned.count > embedded.count ? scanned : embedded
      }
    }.joined(separator: "\n\n")
  }

  static func run(arguments: [String], input: Data) throws -> Data {
    let configuredNode = Bundle.main.infoDictionary?["NodeExecutable"] as? String
    let bundledNode = Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent(
      "node")
    guard let bridge = Bundle.main.url(forResource: "desktop", withExtension: "cjs"),
      let node = configuredNode ?? bundledNode?.path,
      FileManager.default.isExecutableFile(atPath: node)
    else {
      throw Problem(error: "Rebuild Resume Grader from the project folder.")
    }
    let process = Process()
    let directory = Session.path.deletingLastPathComponent()
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    process.currentDirectoryURL = directory
    process.environment = ["HOME": NSHomeDirectory(), "PATH": "/usr/bin:/bin"]
    process.executableURL = URL(fileURLWithPath: node)
    process.arguments = [bridge.path] + arguments
    let writer = Pipe()
    let reader = Pipe()
    process.standardInput = writer
    process.standardOutput = reader
    process.standardError = FileHandle.nullDevice
    try process.run()
    try writer.fileHandleForWriting.write(contentsOf: input)
    try writer.fileHandleForWriting.close()
    let output = reader.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
      throw Problem(error: "Grader unavailable. Rebuild the app in the project folder.")
    }
    return output
  }

  static func preview(_ url: URL) throws -> String {
    let input = Data(try extract(url).utf8)
    let output = try run(arguments: ["--preview"], input: input)
    return String(decoding: output, as: UTF8.self)
  }

  static func grade(text: String, job: String, key: String?) throws -> Grade {
    var payload = ["description": job, "resumeText": text]
    payload["appKey"] = key
    let output = try run(arguments: ["--grade"], input: JSONEncoder().encode(payload))
    let decoder = JSONDecoder()
    if let problem = try? decoder.decode(Problem.self, from: output) { throw problem }
    guard let grade = try? decoder.decode(Grade.self, from: output) else {
      throw Problem(error: "Grader unavailable. Run pnpm mac:build in the project folder.")
    }
    return grade
  }
}
