import PDFKit
import SwiftUI

struct JobEditor: View {
  @Binding var text: String
  var body: some View {
    TextEditor(text: $text).font(.system(size: 14)).scrollContentBackground(.hidden)
      .padding(8).card(9)
      .overlay(alignment: .topLeading) {
        if text.isEmpty {
          Text("Paste responsibilities, skills and requirements…")
            .font(.system(size: 14)).foregroundStyle(muted).padding(13).allowsHitTesting(false)
        }
      }
  }
}

struct JobSheet: View {
  var review: Review
  @State private var role = ""
  @State private var job = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 15) {
      Text("Job description").font(.title2.bold())
      TextField("Role title (optional)", text: $role).textFieldStyle(.plain).padding(11).card(9)
      JobEditor(text: $job)
      if review.completed > 0
        || review.session.entries.contains(where: { $0.decision != .unreviewed })
      {
        Text("Changing the role or job clears scores and decisions. Files and notes are kept.")
          .foregroundStyle(.orange)
      }
      HStack {
        Spacer()
        Button("Cancel") { review.panel = nil }.keyboardShortcut(.cancelAction)
        Button("Save job") {
          review.setJob(role: role, job: job)
          review.panel = nil
        }
        .buttonStyle(ActionStyle(primary: true)).disabled(
          job.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
    }.padding(24).frame(width: 540, height: 445).background(canvas)
      .onAppear {
        role = review.session.role
        job = review.session.job
      }
  }
}

struct SettingsSheet: View {
  var review: Review
  @State private var key = ""
  @State private var note: String?
  @State private var removing = false
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Text("Settings").font(.title2.bold())
        Spacer()
        Button("Done") { review.panel = nil }.keyboardShortcut(.cancelAction)
      }
      VStack(alignment: .leading, spacing: 13) {
        HStack {
          Image(systemName: "key.fill").foregroundStyle(blue)
          Text("OpenRouter").font(.headline)
          Spacer()
          Text(review.keySource).foregroundStyle(review.ready ? sea : .orange).fontWeight(.medium)
        }
        Text("Perplexity Decider v1.3 · Free").foregroundStyle(muted)
        SecureField("Paste an OpenRouter API key", text: $key).textFieldStyle(.plain).padding(11)
          .card(8)
        HStack {
          Link("Get a key ↗", destination: URL(string: "https://openrouter.ai/settings/keys")!)
          Spacer()
          if review.hasAppKey {
            Button("Remove", role: .destructive) { removing = true }
          }
          Button(review.hasAppKey ? "Replace key" : "Save key") {
            do {
              try Keys.save(key)
              key = ""
              note = "Saved in Keychain. The next uncached grade will use this key."
              Task { await review.refreshKeys() }
            } catch { note = error.localizedDescription }
          }.buttonStyle(ActionStyle(primary: true)).disabled(key.isEmpty)
        }
        if let status = review.keyError ?? note {
          Text(status).font(.callout).fixedSize(horizontal: false, vertical: true)
        }
        Text(
          "The app stores your key in macOS Keychain. Saving a key makes no API request and does not verify your balance."
        )
        .foregroundStyle(muted).fixedSize(horizontal: false, vertical: true)
      }.padding(18).card()
      Text("PRIVACY & STORAGE").captionLabel()
      Text(
        "This Mac stores your current job, file paths, notes, decisions and scores. New review clears the workspace. Cached results are kept separately. CSV exports include filenames and notes."
      )
      .foregroundStyle(muted).fixedSize(horizontal: false, vertical: true)
      Text(
        "Grading sends the job and redacted text to OpenRouter, one resume at a time. Notes, filenames and original PDFs stay on your Mac."
      )
      .foregroundStyle(muted).fixedSize(horizontal: false, vertical: true)
    }.padding(24).frame(width: 500).background(canvas)
      .task { await review.refreshKeys() }
      .alert("Remove the Keychain key?", isPresented: $removing) {
        Button("Cancel", role: .cancel) {}
        Button("Remove", role: .destructive) {
          do {
            try Keys.remove()
            note = "Keychain key removed."
            Task { await review.refreshKeys() }
          } catch { note = error.localizedDescription }
        }
      } message: {
        Text(
          "You will need to add a key to grade new files. Your saved results will stay available.")
      }
  }
}

struct PreviewSheet: View {
  let url: URL
  @Environment(\.dismiss) var dismiss
  @State private var showText = false
  @State private var redacted: String?
  @State private var errorMessage: String?
  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Text(url.lastPathComponent).font(.headline).lineLimit(1)
        Spacer()
        Picker("Preview", selection: $showText) {
          Text("Original").tag(false)
          Text("Grading text").tag(true)
        }.pickerStyle(.segmented).labelsHidden().fixedSize()
        Button("Open original") { NSWorkspace.shared.open(url) }
        Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
      }.padding(15)
      Divider()
      if showText {
        VStack(alignment: .leading, spacing: 12) {
          Label(
            "Resume text after automatic redaction. The same request includes the job. This preview makes no API call.",
            systemImage: "lock.shield"
          ).foregroundStyle(muted)
          if let redacted {
            ScrollView {
              Text(redacted).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
          } else if let errorMessage {
            Text(errorMessage)
          } else {
            ProgressView("Reading document…")
          }
          Spacer(minLength: 0)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
          .task {
            guard redacted == nil else { return }
            do { redacted = try await Task.detached { try Reading.preview(url) }.value } catch {
              errorMessage = error.localizedDescription
            }
          }
      } else if url.pathExtension.lowercased() == "pdf" {
        DocumentView(url: url)
      } else {
        ScrollView {
          Text((try? String(contentsOf: url, encoding: .utf8)) ?? "Unable to read this file.")
            .textSelection(.enabled).padding()
        }
      }
    }.frame(
      width: min(760, (NSScreen.main?.visibleFrame.width ?? 1000) * 0.76),
      height: min(810, (NSScreen.main?.visibleFrame.height ?? 800) * 0.81))
  }
}

struct DocumentView: NSViewRepresentable {
  let url: URL
  func makeNSView(context: Context) -> PDFView {
    let view = PDFView()
    view.displayMode = .singlePageContinuous
    view.document = PDFDocument(url: url)
    view.autoScales = true
    return view
  }
  func updateNSView(_ view: PDFView, context: Context) {}
}
