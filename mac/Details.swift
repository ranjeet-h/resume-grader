import SwiftUI

struct Queue: View {
  @Bindable var review: Review
  var body: some View {
    VStack(alignment: .leading, spacing: 11) {
      HStack {
        Text(review.filter?.rawValue ?? "All resumes").font(.headline)
        Spacer()
        Picker("Sort by", selection: $review.order) {
          ForEach(["Added", "Name", "Score"], id: \.self) { Text($0) }
        }.labelsHidden().frame(width: 84).help("Sort resumes")
      }.padding(.horizontal, 14).padding(.top, 16)
      HStack {
        Image(systemName: "magnifyingglass").foregroundStyle(muted)
        TextField("Search files or notes", text: $review.search).textFieldStyle(.plain)
        if !review.search.isEmpty {
          Button {
            review.search = ""
          } label: {
            Image(systemName: "xmark.circle.fill")
          }.buttonStyle(.plain)
        }
      }.padding(9).background(canvas, in: RoundedRectangle(cornerRadius: 8)).padding(
        .horizontal, 12)
      ScrollView {
        LazyVStack(spacing: 5) {
          let selectedID = review.current?.id
          ForEach(review.visible) { entry in
            Button {
              review.selected = entry.id
            } label: {
              HStack(spacing: 9) {
                Image(systemName: "doc.text.fill").font(.system(size: 16))
                  .foregroundStyle(
                    entry.url.pathExtension.lowercased() == "pdf"
                      ? Color(red: 0.84, green: 0.31, blue: 0.29) : blue)
                VStack(alignment: .leading, spacing: 5) {
                  Text(entry.url.lastPathComponent).lineLimit(1).truncationMode(.middle).fontWeight(
                    .medium)
                  if review.active == entry.id {
                    Text("Processing…").foregroundStyle(blue).font(.caption)
                  } else if entry.problem != nil {
                    Text("Needs attention").foregroundStyle(.orange).font(.caption)
                  } else {
                    Label(
                      entry.grade == nil && entry.decision == .unreviewed
                        ? "Ready to grade" : entry.decision.rawValue,
                      systemImage: entry.decision.symbol
                    )
                    .font(.caption).foregroundStyle(entry.decision.tint)
                  }
                }
                Spacer(minLength: 1)
                if let g = entry.grade {
                  Text(g.score.formatted(.number.precision(.fractionLength(1)))).font(
                    .system(size: 14, weight: .bold, design: .rounded)
                  ).monospacedDigit()
                } else if review.active == entry.id {
                  ProgressView().controlSize(.small)
                }
              }
              .padding(.horizontal, 12).frame(height: 60)
              .background(
                selectedID == entry.id ? blue.opacity(0.09) : .clear,
                in: RoundedRectangle(cornerRadius: 10)
              )
              .overlay(
                RoundedRectangle(cornerRadius: 10).stroke(
                  selectedID == entry.id ? blue.opacity(0.34) : .clear)
              )
              .contentShape(Rectangle())
            }.buttonStyle(.plain).help(entry.url.path)
          }
        }.padding(.horizontal, 9)
      }
    }.background(.white)
  }
}

struct Details: View {
  @Bindable var review: Review
  let item: Candidate
  @State private var confirmRemoval = false
  @State private var showJob = false
  @State private var notes = ""
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        HStack {
          VStack(alignment: .leading, spacing: 4) {
            Text(item.name).lineLimit(2).truncationMode(.middle).font(
              .system(size: 18, weight: .bold))
            Text(item.url.pathExtension.uppercased() + "   ·   " + item.decision.rawValue).font(
              .callout
            ).foregroundStyle(muted)
          }
          Spacer()
          Button {
            review.panel = .preview
          } label: {
            Label("Preview", systemImage: "eye")
          }
          .buttonStyle(ActionStyle())
          Menu {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
            Button("Remove from review", role: .destructive) { confirmRemoval = true }.disabled(
              review.busy)
          } label: {
            Image(systemName: "ellipsis.circle")
          }
          .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        }
        if let grade = item.grade {
          Breakdown(grade: grade)
        } else {
          VStack(spacing: 13) {
            if review.active == item.id {
              ProgressView()
            } else {
              Image(
                systemName: item.problem == nil ? "chart.bar.xaxis" : "exclamationmark.triangle"
              )
              .font(.system(size: 28)).foregroundStyle(blue)
            }
            Text(
              review.active == item.id ? "Processing resume…" : item.problem ?? "Ready for grading"
            )
            .fontWeight(.semibold).multilineTextAlignment(.center)
            if !review.busy
              && !review.session.job.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
              && review.ready
            {
              Button {
                Task { await review.grade(item.id) }
              } label: {
                Text(item.problem == nil ? "Grade this file" : "Retry this file")
              }.buttonStyle(ActionStyle())
            }
          }.padding(24).frame(maxWidth: .infinity).card()
        }
        Text("YOUR DECISION").captionLabel()
        HStack(spacing: 7) {
          ForEach([Decision.shortlisted, .hold, .pass], id: \.self) { decision in
            let chosen = item.decision == decision
            Button {
              review.change(item.id) { $0.decision = chosen ? .unreviewed : decision }
            } label: {
              HStack(spacing: 5) {
                Image(systemName: decision.symbol)
                Text(decision == .shortlisted && !chosen ? "Shortlist" : decision.rawValue)
              }.font(.system(size: 12, weight: .semibold))
                .frame(maxWidth: .infinity).frame(height: 36)
                .foregroundStyle(chosen ? Color.white : ink)
                .background(
                  chosen ? (decision == .shortlisted ? sea : blue) : Color.white,
                  in: RoundedRectangle(cornerRadius: 9)
                )
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(chosen ? .clear : line))
                .contentShape(Rectangle())
            }.buttonStyle(.plain).help(chosen ? "Return to unreviewed" : decision.rawValue)
          }
        }
        TextField("Private notes for this resume…", text: $notes, axis: .vertical)
          .textFieldStyle(.plain).lineLimit(2...6).padding(12).card(10)
          .onAppear { notes = item.notes }
          .onChange(of: notes) { review.change(item.id) { $0.notes = notes } }
        DisclosureGroup("Job description", isExpanded: $showJob) {
          Text(review.session.job).textSelection(.enabled).frame(
            maxWidth: .infinity, alignment: .leading
          ).padding(.top, 8)
        }.foregroundStyle(muted)
      }.padding(19).frame(maxWidth: .infinity, alignment: .leading)
    }.alert("Remove this resume?", isPresented: $confirmRemoval) {
      Button("Cancel", role: .cancel) {}
      Button("Remove", role: .destructive) { review.session.entries.removeAll { $0.id == item.id } }
    } message: {
      Text("Its notes and review status will be cleared. The original document stays on your Mac.")
    }
  }
}

struct Breakdown: View {
  let grade: Grade
  var body: some View {
    VStack(alignment: .leading, spacing: 11) {
      HStack(spacing: 15) {
        ZStack {
          Circle().stroke(line, lineWidth: 6)
          Circle().trim(from: 0, to: grade.score / 100).stroke(
            blue, style: StrokeStyle(lineWidth: 6, lineCap: .round)
          ).rotationEffect(.degrees(-90))
          Text(grade.score.formatted(.number.precision(.fractionLength(1)))).font(
            .system(size: 19, weight: .bold, design: .rounded))
        }.frame(width: 69, height: 69)
        VStack(alignment: .leading, spacing: 5) {
          Text("Rubric score / 100").font(.headline)
          Text("For human review. This score is not a hiring probability.").font(.caption)
            .foregroundStyle(muted).fixedSize(horizontal: false, vertical: true)
        }
        if grade.cached {
          Image(systemName: "clock.arrow.circlepath").foregroundStyle(sea).help("Cached score")
        }
      }
      Divider()
      metric("Required skills", grade.skills)
      metric("Experience", grade.experience)
      metric("Seniority", grade.seniority)
      metric("Domain", grade.domain)
      metric("Must-have probability", grade.mustHaves)
    }.padding(17).card()
  }
  private func metric(_ title: String, _ value: Double) -> some View {
    HStack(spacing: 9) {
      Text(title).font(.system(size: 12)).frame(width: 132, alignment: .leading)
      GeometryReader { geo in
        Capsule().fill(canvas).overlay(alignment: .leading) {
          Capsule().fill(blue.opacity(0.82)).frame(width: geo.size.width * value)
        }
      }.frame(height: 7)
      Text(value.formatted(.percent.precision(.fractionLength(0)))).font(.callout.weight(.medium))
        .monospacedDigit().frame(width: 41, alignment: .trailing)
    }
  }
}
