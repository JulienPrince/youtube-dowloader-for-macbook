import SwiftUI

struct ContentView: View {
    @StateObject private var manager = DownloadManager()
    @State private var url = ""
    @State private var selectedFormat = DownloadFormat.all[0]
    @State private var showLog = false
    @State private var downloadPlaylist = false

    @AppStorage("outputFolderPath") private var outputFolderPath: String =
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!.path

    private var outputFolder: URL { URL(fileURLWithPath: outputFolderPath) }

    private var hasPlaylist: Bool {
        url.contains("list=") || url.contains("/playlist")
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(spacing: 20) {
                    if !manager.missingDeps.isEmpty {
                        missingDepsBanner
                    }
                    urlSection
                    formatSection
                    outputSection
                    if manager.isDownloading || !manager.statusMessage.isEmpty {
                        progressSection
                    }
                    if let error = manager.lastError {
                        errorBanner(error)
                    }
                    actionButtons
                    logSection
                }
                .padding()
            }
        }
        .frame(minWidth: 540, minHeight: 440)
        .onAppear { manager.checkDependencies() }
    }

    // MARK: - Sections

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.title)
                .foregroundStyle(.red)
            Text("YT Downloader")
                .font(.title2)
                .fontWeight(.semibold)
            Spacer()
            Text("yt-dlp + ffmpeg")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
    }

    private var urlSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("URL YouTube", systemImage: "link")
                .font(.headline)
            HStack {
                TextField("https://youtu.be/...", text: $url)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { startDownload() }
                Button {
                    if let str = NSPasteboard.general.string(forType: .string) {
                        url = str
                    }
                } label: {
                    Image(systemName: "doc.on.clipboard")
                }
                .help("Coller depuis le presse-papiers")
                if !url.isEmpty {
                    Button {
                        url = ""
                        downloadPlaylist = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            if hasPlaylist {
                Toggle(isOn: $downloadPlaylist) {
                    HStack(spacing: 6) {
                        Image(systemName: "list.bullet")
                            .foregroundStyle(downloadPlaylist ? Color.accentColor : Color.secondary)
                        Text("Télécharger toute la playlist")
                            .font(.subheadline)
                            .foregroundStyle(downloadPlaylist ? .primary : .secondary)
                    }
                }
                .toggleStyle(.checkbox)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: hasPlaylist)
    }

    private var formatSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Format", systemImage: "square.and.arrow.down")
                .font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(DownloadFormat.all) { format in
                    FormatCard(format: format, isSelected: selectedFormat == format)
                        .onTapGesture { selectedFormat = format }
                }
            }
        }
    }

    private var outputSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Dossier de sortie", systemImage: "folder")
                .font(.headline)
            HStack(spacing: 8) {
                Image(systemName: "folder.fill")
                    .foregroundStyle(.yellow)
                VStack(alignment: .leading, spacing: 2) {
                    Text(outputFolder.lastPathComponent)
                        .fontWeight(.medium)
                        .lineLimit(1)
                    Text(outputFolder.deletingLastPathComponent().path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                Button("Choisir...") { pickFolder() }
                    .buttonStyle(.bordered)
                Button {
                    NSWorkspace.shared.open(outputFolder)
                } label: {
                    Image(systemName: "arrow.up.right.square")
                }
                .buttonStyle(.bordered)
                .help("Ouvrir le dossier")
            }
            .padding(10)
            .background(.quaternary)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    private var progressSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(manager.statusMessage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                if manager.progress > 0 && manager.progress < 1 {
                    Text("\(Int(manager.progress * 100))%")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            ProgressView(value: manager.isDownloading ? manager.progress : 1.0)
                .progressViewStyle(.linear)
                .tint(manager.statusMessage.contains("Erreur") ? .red : .accentColor)
        }
        .padding(12)
        .background(.quaternary)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var missingDepsBanner: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 3) {
                Text("Dépendances manquantes : \(manager.missingDeps.joined(separator: ", "))")
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundStyle(.orange)
                Text("brew install yt-dlp ffmpeg")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.orange.opacity(0.3), lineWidth: 1))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
            Text(message)
                .font(.caption)
                .foregroundStyle(.red)
                .lineLimit(3)
                .textSelection(.enabled)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.red.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var actionButtons: some View {
        HStack {
            if manager.isDownloading {
                Button("Annuler") { manager.cancel() }
                    .buttonStyle(.bordered)
                    .tint(.red)
            }
            Spacer()
            Button {
                startDownload()
            } label: {
                if manager.isDownloading {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("En cours...")
                    }
                } else {
                    Label("Télécharger", systemImage: "arrow.down.circle.fill")
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(url.trimmingCharacters(in: .whitespaces).isEmpty || manager.isDownloading)
            .keyboardShortcut(.return, modifiers: .command)
        }
    }

    private var logSection: some View {
        DisclosureGroup(isExpanded: $showLog) {
            ScrollViewReader { proxy in
                ScrollView {
                    Text(manager.log.isEmpty ? "Aucune activité" : manager.log)
                        .font(.system(.caption, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .textSelection(.enabled)
                        .id("logBottom")
                }
                .frame(height: 160)
                .background(Color(NSColor.textBackgroundColor).opacity(0.5))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .onChange(of: manager.log) { _ in
                    proxy.scrollTo("logBottom", anchor: .bottom)
                }
            }
        } label: {
            Label("Journal", systemImage: "doc.text")
                .font(.subheadline)
        }
    }

    // MARK: - Actions

    private func startDownload() {
        manager.download(
            url: url.trimmingCharacters(in: .whitespaces),
            format: selectedFormat,
            outputFolder: outputFolder,
            downloadPlaylist: downloadPlaylist
        )
        showLog = true
    }

    private func pickFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = outputFolder
        panel.prompt = "Choisir"
        if panel.runModal() == .OK, let picked = panel.url {
            outputFolderPath = picked.path
        }
    }
}

// MARK: - FormatCard

struct FormatCard: View {
    let format: DownloadFormat
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: format.icon)
                .font(.system(size: 13, weight: .medium))
            Text(format.label)
                .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(isSelected ? .white : .primary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .padding(.horizontal, 8)
        .background(isSelected ? Color.accentColor : Color.primary.opacity(0.07))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
        )
        .contentShape(Rectangle())
    }
}
