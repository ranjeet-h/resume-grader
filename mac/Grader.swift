import SwiftUI

let ink = Color(red: 0.105, green: 0.15, blue: 0.24)
let blue = Color(red: 0.22, green: 0.33, blue: 0.85)
let sea = Color(red: 0.015, green: 0.49, blue: 0.39)
let muted = Color(red: 0.36, green: 0.41, blue: 0.51)
let canvas = Color(red: 0.965, green: 0.972, blue: 0.988)
let line = Color(red: 0.875, green: 0.897, blue: 0.93)

extension View {
  func card(_ radius: CGFloat = 14) -> some View {
    background(.white, in: RoundedRectangle(cornerRadius: radius))
      .overlay(RoundedRectangle(cornerRadius: radius).stroke(line))
  }
  func captionLabel() -> some View {
    font(.system(size: 10, weight: .bold)).tracking(1.15).foregroundStyle(muted)
  }
}

struct ActionStyle: ButtonStyle {
  var primary = false
  @Environment(\.isEnabled) var enabled
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.system(size: 13, weight: .semibold))
      .padding(.horizontal, 14).frame(height: 35)
      .foregroundStyle(primary ? Color.white : ink)
      .background(primary ? blue : .white, in: RoundedRectangle(cornerRadius: 9))
      .overlay(RoundedRectangle(cornerRadius: 9).stroke(primary ? .clear : line))
      .opacity(!enabled ? 0.48 : configuration.isPressed ? 0.72 : 1)
      .contentShape(Rectangle())
  }
}

@main
struct ResumeGrader: App {
  @State private var review = Review()

  init() {
    // One-time migration for an existing CLI installation. Never accept a key in argv.
    if CommandLine.arguments.dropFirst().first == "--import-key-stdin" {
      do {
        guard try Keys.read() == nil else { exit(2) }
        let input = FileHandle.standardInput.readDataToEndOfFile()
        try Keys.save(String(decoding: input, as: UTF8.self))
        exit(0)
      } catch { exit(1) }
    }
  }
  var body: some Scene {
    Window("Resume Grader", id: "grader") {
      Workspace(review: review).preferredColorScheme(.light).tint(blue)
    }
    .defaultSize(width: 1030, height: 720)
    .windowResizability(.contentMinSize)
    .commands {
      CommandGroup(replacing: .appSettings) {
        Button("Settings…") { review.panel = .settings }
          .keyboardShortcut(",").disabled(review.busy || review.panel != nil)
      }
      CommandGroup(replacing: .newItem) {
        Button("Add resumes…") { review.choose() }
          .keyboardShortcut("o").disabled(review.busy || review.panel != nil)
      }
    }
  }
}

struct Workspace: View {
  @Bindable var review: Review
  @State private var reset = false
  @State private var targeted = false
  @Environment(\.scenePhase) private var phase
  private var empty: Bool { review.session.entries.isEmpty }

  var body: some View {
    HStack(spacing: 0) {
      sidebar
      VStack(spacing: 0) {
        header
        Divider()
        if let notice = review.saveError ?? review.notice {
          HStack {
            Image(systemName: "exclamationmark.circle.fill")
            Text(notice).lineLimit(3).help(notice)
            Spacer()
            if review.saveError == nil {
              Button {
                review.notice = nil
              } label: {
                Image(systemName: "xmark")
              }.buttonStyle(.plain)
            }
          }.padding(12).foregroundStyle(Color.brown).background(Color.orange.opacity(0.09))
        }
        if empty {
          welcome
        } else {
          HStack(spacing: 0) {
            Queue(review: review).frame(width: 287)
            Divider()
            if let item = review.current {
              Details(review: review, item: item).id(item.id)
            } else {
              ContentUnavailableView(
                "No matching resumes", systemImage: "magnifyingglass",
                description: Text("Try a different search or select All resumes."))
            }
          }
          Divider()
          bottom
        }
      }.background(canvas)
        .overlay {
          if targeted && !review.busy {
            RoundedRectangle(cornerRadius: 15).stroke(
              blue, style: StrokeStyle(lineWidth: 3, dash: [8])
            )
            .padding(5).background(blue.opacity(0.08)).allowsHitTesting(false)
          }
        }
        .dropDestination(for: URL.self) { urls, _ in
          guard !review.busy else { return false }
          review.add(urls)
          return true
        } isTargeted: {
          targeted = $0
        }
    }
    .foregroundStyle(ink).frame(minWidth: 936, minHeight: 610)
    .task { await review.refreshKeys() }
    .onChange(of: phase) { if phase == .active { review.checkFiles() } }
    .sheet(item: $review.panel) { panel in
      switch panel {
      case .job: JobSheet(review: review)
      case .settings: SettingsSheet(review: review)
      case .preview:
        if let current = review.current { PreviewSheet(url: current.url).id(current.id) }
      }
    }
    .alert("Start a new review?", isPresented: $reset) {
      Button("Cancel", role: .cancel) {}
      Button("Start new review", role: .destructive) { review.reset() }
    } message: {
      Text(
        "This clears the current job, notes and shortlist. Export first if you need a copy. Original files and cached scores stay on this Mac."
      )
    }
  }

  private var sidebar: some View {
    VStack(alignment: .leading, spacing: 5) {
      HStack(spacing: 10) {
        Image(systemName: "doc.text.fill").font(.system(size: 17, weight: .semibold))
          .frame(width: 34, height: 34).background(blue, in: RoundedRectangle(cornerRadius: 10))
          .overlay(alignment: .bottomTrailing) {
            Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette)
              .foregroundStyle(ink, Color.mint).offset(x: 3, y: 2)
          }
        VStack(alignment: .leading, spacing: 1) {
          Text("Resume Grader").font(.system(size: 15, weight: .bold))
          Text("Review workspace").font(.caption).foregroundStyle(.white.opacity(0.68))
        }
      }.padding(.leading, 8).padding(.top, 19).padding(.bottom, 25)
      Text("INBOX").font(.system(size: 10, weight: .bold)).tracking(1.4)
        .foregroundStyle(.white.opacity(0.58)).padding(.leading, 12).padding(.bottom, 6)
      folder(nil)
      ForEach(Decision.allCases, id: \.self) { folder($0) }
      Divider().overlay(.white.opacity(0.13)).padding(.vertical, 11)
      sideAction("New review", "plus.square") { reset = true }.disabled(
        review.busy || (empty && review.session.job.isEmpty))
      Spacer()
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 7) {
          Circle().fill(review.ready ? Color.mint : .orange).frame(width: 7, height: 7)
          Text("OpenRouter").fontWeight(.medium)
        }
        Text("Decider v1.3  ·  Free").font(.callout).foregroundStyle(.white.opacity(0.72))
        Text(review.keySource).font(.caption).foregroundStyle(.white.opacity(0.72))
      }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 12))
      sideAction("Settings", "gearshape") { review.panel = .settings }.disabled(review.busy)
        .padding(.bottom, 12)
    }.foregroundStyle(.white).padding(.horizontal, 12).frame(width: 202)
      .background(Color(red: 0.078, green: 0.115, blue: 0.20))
  }

  private func sideAction(_ title: String, _ icon: String, action: @escaping () -> Void)
    -> some View
  {
    Button(action: action) {
      HStack {
        Image(systemName: icon).frame(width: 20)
        Text(title)
        Spacer()
      }
      .padding(11).contentShape(Rectangle())
    }.buttonStyle(.plain)
  }

  private func folder(_ choice: Decision?) -> some View {
    let chosen = review.filter == choice
    let count = review.session.entries.filter { choice == nil || $0.decision == choice }.count
    return Button {
      review.filter = choice
      review.search = ""
      review.selected = review.visible.first?.id
    } label: {
      HStack(spacing: 9) {
        Image(systemName: choice?.symbol ?? "tray.full.fill").frame(width: 18)
          .foregroundStyle(
            choice == .shortlisted ? Color.mint : choice == .hold ? .orange : .white.opacity(0.85))
        Text(choice?.rawValue ?? "All resumes").fontWeight(chosen ? .semibold : .regular)
        Spacer()
        Text("\(count)").monospacedDigit().font(.caption.weight(.semibold))
          .frame(minWidth: 15).padding(.horizontal, 4).padding(.vertical, 3)
          .background(.white.opacity(0.1), in: Capsule())
      }.padding(.horizontal, 11).frame(height: 38)
        .background(chosen ? blue : .clear, in: RoundedRectangle(cornerRadius: 9))
        .contentShape(Rectangle())
    }.buttonStyle(.plain).disabled(empty && choice != nil)
  }

  private var header: some View {
    HStack(spacing: 10) {
      VStack(alignment: .leading, spacing: 5) {
        Text("CURRENT REVIEW").captionLabel()
        Text(
          review.session.role.isEmpty
            ? (review.session.job.isEmpty ? "New review" : "Untitled role") : review.session.role
        )
        .font(.system(size: 22, weight: .bold)).lineLimit(1)
      }
      Spacer()
      if !empty {
        Button {
          review.panel = .job
        } label: {
          Label(
            review.session.job.isEmpty ? "Add job" : "Edit job", systemImage: "square.and.pencil")
        }.buttonStyle(ActionStyle()).disabled(review.busy)
        Button {
          review.choose()
        } label: {
          Label("Add resumes", systemImage: "plus")
        }.buttonStyle(ActionStyle(primary: true)).disabled(review.busy)
      } else {
        Label("Saved on this Mac", systemImage: "internaldrive").foregroundStyle(muted).font(
          .callout)
      }
    }.padding(.horizontal, 24).frame(height: 83).background(.white)
  }

  private var welcome: some View {
    VStack(alignment: .leading, spacing: 17) {
      Text("Set up your review").font(.system(size: 24, weight: .bold))
      HStack(spacing: 16) {
        VStack(alignment: .leading, spacing: 14) {
          Label("1   Job description", systemImage: "briefcase").font(
            .system(size: 16, weight: .semibold))
          TextField("Role title (optional)", text: $review.session.role)
            .textFieldStyle(.plain).padding(11).card(8)
          JobEditor(text: $review.session.job)
        }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity).card()
        Button {
          review.choose()
        } label: {
          VStack(spacing: 12) {
            Label("2   Resumes", systemImage: "doc.on.doc").font(
              .system(size: 16, weight: .semibold)
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: 10) {
              ZStack {
                ForEach([-14.0, 14.0], id: \.self) { angle in
                  RoundedRectangle(cornerRadius: 9).fill(blue.opacity(0.16)).frame(
                    width: 57, height: 71
                  )
                  .rotationEffect(.degrees(angle)).offset(x: angle, y: 4)
                }
                Image(systemName: "doc.text.fill").resizable().scaledToFit().frame(height: 66)
                  .foregroundStyle(blue)
                Image(systemName: "plus.circle.fill").font(.system(size: 26)).symbolRenderingMode(
                  .palette
                )
                .foregroundStyle(.white, sea).offset(x: 23, y: 26)
              }.padding(.bottom, 12)
              Text("Drop resumes here").font(.system(size: 17, weight: .semibold))
              Text("Multiple PDFs, scans or TXT files").foregroundStyle(muted).font(.callout)
              Text("Browse files").fontWeight(.semibold).foregroundStyle(.white)
                .padding(.horizontal, 19).padding(.vertical, 10).background(
                  blue, in: RoundedRectangle(cornerRadius: 9)
                ).padding(.top, 6)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
              .background(blue.opacity(0.035), in: RoundedRectangle(cornerRadius: 12))
              .overlay(
                RoundedRectangle(cornerRadius: 12).stroke(
                  blue.opacity(0.45), style: StrokeStyle(lineWidth: 1.3, dash: [6, 5])))
          }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity).card().contentShape(
            Rectangle())
        }.buttonStyle(.plain)
      }.frame(maxHeight: 400)
      Label(
        "Grading sends the job and redacted text to OpenRouter. Use Preview to check the text first. Redaction can miss personal details.",
        systemImage: "lock.shield"
      )
      .font(.callout).foregroundStyle(muted).fixedSize(horizontal: false, vertical: true)
    }.padding(26).frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var bottom: some View {
    HStack(spacing: 14) {
      VStack(alignment: .leading, spacing: 6) {
        Text(
          review.busy
            ? (review.pausing
              ? "Pausing…" : "Grading · \(review.completed)/\(review.session.entries.count) done")
            : "\(review.completed) of \(review.session.entries.count) graded"
        )
        .fontWeight(.semibold)
        ProgressView(
          value: Double(review.completed), total: Double(max(1, review.session.entries.count))
        ).frame(width: 145)
      }
      Text("OpenRouter receives the job and redacted text. Check for missed personal details.")
        .font(.caption).foregroundStyle(muted).fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
      Menu {
        Button("All resumes") { review.export(review.session.entries) }
        Button("Shortlist only") {
          review.export(review.session.entries.filter { $0.decision == .shortlisted })
        }
        .disabled(!review.session.entries.contains { $0.decision == .shortlisted })
        Button("Current view") { review.export(review.visible) }.disabled(review.visible.isEmpty)
      } label: {
        Label("Export CSV", systemImage: "square.and.arrow.up")
      }
      .fixedSize().controlSize(.large)
      if review.busy {
        Button {
          review.pausing = true
        } label: {
          Label("Pause", systemImage: "pause.fill")
        }
        .buttonStyle(ActionStyle()).disabled(review.pausing)
      } else {
        Button {
          if review.session.job.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            review.panel = .job
          } else if !review.ready {
            review.panel = .settings
          } else {
            Task { await review.grade() }
          }
        } label: {
          Text(
            review.remaining == 0
              ? "All graded"
              : review.session.job.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "Add job" : !review.ready ? "Set up key" : "Grade all (\(review.remaining))")
        }.buttonStyle(ActionStyle(primary: true)).disabled(review.remaining == 0)
      }
    }.padding(.horizontal, 18).frame(height: 72).background(.white)
  }
}
