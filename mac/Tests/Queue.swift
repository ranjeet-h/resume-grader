import SwiftUI

let sea = Color.green

@main
struct QueueChecks {
  @MainActor static func main() async throws {
    let temp = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: temp) }
    let storage = temp.appending(path: "test.json")
    let review = Review(storage: storage)
    review.setJob(role: "Engineering", job: "Build data systems")
    let inputs = try (1...4).map { i in
      let url = temp.appending(path: "candidate-\(i).txt")
      try "Profile \(i) built reliable data systems and tested customer workflows.".write(
        to: url, atomically: true, encoding: .utf8)
      return url
    }
    review.add(inputs + [inputs[0]])
    precondition(review.remaining == 4)
    let grade = Grade(
      score: 80, skills: 0.8, experience: 0.8, seniority: 0.8, domain: 0.8, mustHaves: 0.8,
      cached: false)
    var calls = 0
    var inFlight = false
    await review.runQueue { text, job in
      precondition(!inFlight && job.contains("Engineering"))
      inFlight = true
      defer { inFlight = false }
      calls += 1
      precondition(text.hasPrefix("Profile \(calls)"))
      await Task.yield()
      await review.runQueue { _, _ in fatalError("Overlapping batch") }
      if calls == 2 { throw Problem(error: "HTTP 429") }
      return grade
    }
    precondition(calls == 2 && review.completed == 1 && review.notice == "HTTP 429")
    await review.runQueue { text, _ in
      calls += 1
      precondition(text.hasPrefix("Profile 2"))
      review.pausing = true
      return grade
    }
    precondition(calls == 3 && review.completed == 2 && review.remaining == 2)
    await review.runQueue(review.session.entries[3].id) { text, _ in
      precondition(text.hasPrefix("Profile 4"))
      return grade
    }
    precondition(review.notice == nil && review.remaining == 1)
    await review.runQueue { text, _ in
      precondition(text.hasPrefix("Profile 3"))
      return grade
    }
    await review.runQueue { _, _ in fatalError("Unexpected repeat") }
    review.change(review.session.entries[1].id) {
      $0.decision = .shortlisted
      $0.notes = "=test, \"quote\""
    }
    let reopened = Review(storage: storage)
    reopened.filter = .shortlisted
    precondition(reopened.completed == 4 && reopened.visible.count == 1)
    let csv = reopened.csv(reopened.visible)
    precondition(
      csv.contains("candidate-2.txt") && !csv.contains("candidate-1.txt")
        && csv.contains("'=test, \"\"quote\"\""))
    reopened.setJob(role: "Design", job: "Design interfaces")
    precondition(
      reopened.completed == 0 && reopened.session.entries.allSatisfy { $0.decision == .unreviewed })
    try FileManager.default.removeItem(at: inputs[1])
    await reopened.runQueue { _, _ in grade }
    precondition(reopened.completed == 3 && reopened.session.entries[1].problem != nil)
    print(
      "Passed offline queue, pause, retry, per-file grading, restoration, export, job change and missing file checks."
    )
  }
}
