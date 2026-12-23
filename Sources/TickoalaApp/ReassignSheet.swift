import SwiftUI
import TickoalaCore

/// Preview and confirm splitting the tail of the running block onto another
/// client. The original client continues running after the split.
struct ReassignSheet: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var now = Date()
    @State private var splitAt = Date().addingTimeInterval(-12 * 60)
    @State private var targetProfileId: Int64?
    @State private var targetProjectId: Int64?
    @State private var loaded = false

    private var running: (status: ProfileStatus, entry: TimeEntry)? {
        for item in model.profiles {
            if let entry = item.runningEntry { return (item, entry) }
        }
        return nil
    }

    private var targetProfiles: [Profile] {
        model.profiles.map(\.profile).filter(\.active)
    }

    private var targetProjects: [Project] {
        guard let targetProfileId else { return [] }
        return model.projects(for: targetProfileId)
    }

    private var preview: ReassignPreview? {
        guard let running, let targetProfileId else { return nil }
        return model.reassignPreview(
            entryId: running.entry.id,
            toProfileId: targetProfileId,
            toProjectId: targetProjectId,
            splitAt: splitAt,
            now: now
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Assign the last minutes to another client")
                        .font(.title3.bold())
                    if let running {
                        Text("Now running: \(running.status.profile.name) · \(running.status.project?.label ?? "no project")")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }

            if running == nil {
                Text("There is no running timer to split.")
                    .foregroundStyle(.secondary)
            } else {
                FormSection(title: "Assign from") {
                    DatePicker("Conversation started", selection: $splitAt, displayedComponents: [.date, .hourAndMinute])
                    HStack(spacing: 6) {
                        Button("Last 12 min") { setBack(12) }
                        Button("Last 30 min") { setBack(30) }
                        Button("Last hour") { setBack(60) }
                        Spacer()
                    }
                    .controlSize(.small)
                }

                FormSection(title: "Assign to") {
                    Picker("Customer", selection: Binding(
                        get: { targetProfileId },
                        set: { newValue in
                            targetProfileId = newValue
                            targetProjectId = newValue.flatMap { model.activeProjectId(for: $0) }
                        }
                    )) {
                        ForEach(targetProfiles, id: \.id) { profile in
                            Text(profile.name).tag(Int64?.some(profile.id))
                        }
                    }
                    Picker("Project", selection: $targetProjectId) {
                        Text("(no project)").tag(Int64?.none)
                        ForEach(targetProjects) { project in
                            Text(project.label).tag(Int64?.some(project.id))
                        }
                    }
                    if targetProjectId == nil, !targetProjects.isEmpty {
                        Button("Choose the active project") {
                            targetProjectId = targetProfiles.first(where: { $0.id == targetProfileId }).flatMap { profile in
                                targetProjects.first(where: { $0.id == model.activeProjectId(for: profile.id) })?.id
                            }
                        }
                        .controlSize(.small)
                    }
                }

                if let preview {
                    FormSection(title: "Preview") {
                        HStack(alignment: .firstTextBaseline) {
                            Text(Formatting.clock(preview.startedAt) + "–" + Formatting.clock(preview.splitAt))
                                .monospacedDigit()
                                .frame(width: 108, alignment: .leading)
                            Text("\(preview.fromProfileName) · \(preview.fromProjectLabel)")
                                .lineLimit(1)
                            Spacer()
                            Text(Formatting.duration(preview.originalSeconds))
                                .monospacedDigit()
                        }
                        HStack(alignment: .firstTextBaseline) {
                            Text(Formatting.clock(preview.splitAt) + "–" + Formatting.clock(preview.now))
                                .monospacedDigit()
                                .frame(width: 108, alignment: .leading)
                            Text("\(preview.toProfileName) · \(preview.toProjectLabel)")
                                .lineLimit(1)
                            Spacer()
                            Text(Formatting.duration(preview.movedSeconds))
                                .monospacedDigit()
                        }
                        HStack {
                            Text("Then continues \(preview.fromProfileName) · \(preview.fromProjectLabel)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("Total \(Formatting.duration(preview.totalBefore)) → \(Formatting.duration(preview.totalAfter))")
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        if preview.totalBefore != preview.totalAfter {
                            Text("The total worked time changes; review the block before confirming.")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                        ForEach(preview.warnings, id: \.self) { warning in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.orange)
                                Text(warning)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .font(.callout)
                        }
                    }
                } else if let error = model.errorMessage {
                    Text(error)
                        .font(.callout)
                        .foregroundStyle(.red)
                }

                HStack {
                    Text("The split is one undo step. Frozen invoices stay unchanged.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Cancel") { dismiss() }
                    Button("Assign time") {
                        guard let running, let targetProfileId,
                              model.confirmReassign(
                                entryId: running.entry.id,
                                toProfileId: targetProfileId,
                                toProjectId: targetProjectId,
                                splitAt: splitAt,
                                now: now
                              ) != nil else { return }
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(preview == nil || preview?.totalBefore != preview?.totalAfter)
                }
            }
        }
        .padding(16)
        .frame(width: 560)
        .tickoalaWindowBackground()
        .onAppear(perform: load)
        .onChange(of: splitAt) { _ in model.errorMessage = nil }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        now = Date()
        let preferred = now.addingTimeInterval(-12 * 60)
        if let running, preferred > running.entry.startedAt {
            splitAt = preferred
        } else if let running {
            let elapsed = max(1, now.timeIntervalSince(running.entry.startedAt))
            splitAt = running.entry.startedAt.addingTimeInterval(min(60, elapsed / 2))
        } else {
            splitAt = preferred
        }
        guard let running else { return }
        let others = targetProfiles.filter { $0.id != running.status.profile.id }
        let chosen = others.first ?? targetProfiles.first
        targetProfileId = chosen?.id
        targetProjectId = chosen.flatMap { model.activeProjectId(for: $0.id) }
    }

    private func setBack(_ minutes: Int) {
        let proposed = now.addingTimeInterval(TimeInterval(-minutes * 60))
        if let running, proposed > running.entry.startedAt {
            splitAt = proposed
        } else if let running {
            splitAt = running.entry.startedAt.addingTimeInterval(60)
        }
    }
}
