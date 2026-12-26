import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Shown instead of the app when the saved data can't be opened (for example after an update that couldn't
/// upgrade it). Nothing is deleted: you can share a copy of your data, or start fresh from your latest safety
/// copy or a backup file, which moves the old files aside inside the app.
struct StoreRecoveryView: View {
    let problem: String
    @State private var lock = AppLock()
    @State private var unlocked = false
    @State private var confirmCopy = false
    @State private var picking = false
    @State private var message: String?
    @State private var finished = false

    private var safetyCopy: SafetyCopies.Copy? { SafetyCopies.latest() }
    private var originalFiles: [URL] {
        guard let url = try? Persistence.storeURL() else { return [] }
        return Persistence.storeFiles(url)
    }

    var body: some View {
        NavigationStack {
            Form {
                Group { // themed rows
                    Section {
                        Text("Steady Strength couldn't open the data saved on this phone. Nothing has been deleted, and an update that fixes the problem will open it again as it is.")
                    }
                    if finished {
                        Section {
                            Text("Your data is back. Close Steady Strength from the app switcher, then open it again.")
                                .accessibilityIdentifier("recoveryFinished")
                        }
                    } else if !unlocked {
                        Section {
                            Button {
                                Task {
                                    lock.configure(enabled: true, timeoutSeconds: 0)
                                    lock.lockNow()
                                    await lock.unlock()
                                    unlocked = !lock.isLocked
                                }
                            } label: {
                                Label("Unlock with \(AppLock.biometryName)", systemImage: AppLock.biometrySymbol)
                            }
                            .accessibilityIdentifier("recoveryUnlock")
                            if let error = lock.lastError { Text(error).font(.footnote).foregroundStyle(.secondary) }
                        } footer: { Text("Unlock to share or bring back your data.") }
                    } else {
                        Section {
                            if let copy = safetyCopy {
                                ShareLink(item: copy.url) {
                                    Label("Share your safety copy (\(copy.date.formatted(date: .abbreviated, time: .shortened)))",
                                          systemImage: "square.and.arrow.up")
                                }
                            }
                            if !originalFiles.isEmpty {
                                ShareLink(items: originalFiles) {
                                    Label("Share the original data files", systemImage: "doc.on.doc")
                                }
                            }
                        } header: { Text("Keep a copy") } footer: {
                            Text("Save these to Files so you have them whatever happens. The safety copy can be restored with Restore from a backup.")
                        }
                        Section {
                            if let copy = safetyCopy {
                                Button("Start fresh from your safety copy") { confirmCopy = true }
                                    .confirmationDialog("Start fresh from your safety copy?", isPresented: $confirmCopy, titleVisibility: .visible) {
                                        Button("Start fresh", role: .destructive) { startFresh(fromFile: copy.url) }
                                    } message: {
                                        Text("Brings back your data as it was on \(copy.date.formatted(date: .abbreviated, time: .shortened)). The files that couldn't be opened are kept inside the app.")
                                    }
                            }
                            Button("Start fresh from a backup file") { picking = true }
                                .fileImporter(isPresented: $picking, allowedContentTypes: [.json]) { picked in
                                    switch picked {
                                    case .success(let url): startFresh(fromFile: url)
                                    case .failure(let error): message = error.localizedDescription
                                    }
                                }
                        } header: { Text("Start fresh") } footer: {
                            Text("Starting fresh moves the files that couldn't be opened into a separate folder inside the app; they are not deleted.")
                        }
                    }
                    Section("Details") {
                        Text(problem).font(.footnote.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
                .listRowBackground(Color.surface)
            }
            .themedList()
            .navigationTitle("Your data couldn't be opened")
            .navigationBarTitleDisplayMode(.inline)
            .alert("Couldn't start fresh", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") { message = nil }
            } message: { Text(message ?? "") }
        }
        .preferredColorScheme(ThemeStore.shared.palette.scheme)
        .tint(Color.gold)
    }

    @MainActor
    private func startFresh(fromFile url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let snap = try DataImport.decode(try Data(contentsOf: url))
            try Persistence.startFresh(storeURL: try Persistence.storeURL(), recoveryRoot: try Persistence.recoveryDirectory(),
                                       restoring: snap)
            finished = true
        } catch {
            message = error.localizedDescription
        }
    }
}
