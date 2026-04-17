import Foundation
import SwiftUI

struct DownloadFormat: Identifiable, Hashable, Equatable {
    let id: String
    let label: String
    let icon: String
    let args: [String]

    static let all: [DownloadFormat] = [
        DownloadFormat(
            id: "mp3",
            label: "MP3",
            icon: "music.note",
            args: ["-f", "bestaudio", "-x", "--audio-format", "mp3", "--audio-quality", "0"]
        ),
        DownloadFormat(
            id: "mp4_best",
            label: "Vidéo (Meilleure)",
            icon: "sparkles.tv",
            args: ["-f", "bestvideo+bestaudio", "--merge-output-format", "mp4"]
        ),
        DownloadFormat(
            id: "mp4_1080",
            label: "1080p",
            icon: "video",
            args: ["-f", "bestvideo[height<=1080]+bestaudio/best[height<=1080]", "--merge-output-format", "mp4"]
        ),
        DownloadFormat(
            id: "mp4_720",
            label: "720p",
            icon: "video",
            args: ["-f", "bestvideo[height<=720]+bestaudio/best[height<=720]", "--merge-output-format", "mp4"]
        ),
        DownloadFormat(
            id: "mp4_480",
            label: "480p",
            icon: "video",
            args: ["-f", "bestvideo[height<=480]+bestaudio/best[height<=480]", "--merge-output-format", "mp4"]
        ),
    ]
}

@MainActor
class DownloadManager: ObservableObject {
    @Published var log = ""
    @Published var isDownloading = false
    @Published var progress: Double = 0
    @Published var statusMessage = ""
    @Published var lastError: String? = nil
    @Published var missingDeps: [String] = []

    private var currentProcess: Process?

    func checkDependencies() {
        missingDeps = ["yt-dlp", "ffmpeg", "ffprobe"].filter { findTool($0) == nil }
    }

    func download(url: String, format: DownloadFormat, outputFolder: URL, downloadPlaylist: Bool = false) {
        guard !url.isEmpty else { return }
        isDownloading = true
        progress = 0
        log = ""
        lastError = nil
        statusMessage = "Démarrage..."

        // Résoudre les chemins sur le MainActor avant d'entrer dans le Task
        let ytdlpPath = findYtDlp()
        let ffmpegLocation = findTool("ffmpeg")
            .map { URL(fileURLWithPath: $0).deletingLastPathComponent().path }
        let processEnv = buildEnv()
        let outputPath = outputFolder.path

        var args = format.args
        if let loc = ffmpegLocation { args += ["--ffmpeg-location", loc] }
        args += [downloadPlaylist ? "--yes-playlist" : "--no-playlist"]
        let outputTemplate = downloadPlaylist
            ? "\(outputPath)/%(playlist_title)s/%(playlist_index)s - %(title)s.%(ext)s"
            : "\(outputPath)/%(title)s.%(ext)s"
        args += ["--newline", "-o", outputTemplate, url]

        // Task (sans detached) hérite du @MainActor → self accessible sans weak
        Task {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: ytdlpPath)
            proc.arguments = args
            proc.environment = processEnv
            currentProcess = proc

            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = pipe

            // AsyncStream bridge les callbacks du pipe vers une séquence async
            let (stream, continuation) = AsyncStream.makeStream(of: String.self)

            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                if data.isEmpty { continuation.finish(); return }
                if let chunk = String(data: data, encoding: .utf8) {
                    continuation.yield(chunk)
                }
            }
            proc.terminationHandler = { _ in continuation.finish() }

            do {
                try proc.run()
            } catch {
                log += "Erreur: \(error.localizedDescription)\n"
                lastError = error.localizedDescription
                isDownloading = false
                statusMessage = "Erreur"
                return
            }

            // Chaque ligne arrive sur le MainActor via await
            for await chunk in stream {
                log += chunk
                parseProgress(chunk)
            }

            let exitCode = proc.terminationStatus
            isDownloading = false
            if exitCode == 0 {
                progress = 1.0
                statusMessage = "Terminé ✓"
            } else {
                progress = 0
                statusMessage = "Erreur (code \(exitCode))"
            }
        }
    }

    func cancel() {
        currentProcess?.terminate()
        isDownloading = false
        statusMessage = "Annulé"
        progress = 0
    }

    private func parseProgress(_ line: String) {
        if line.contains("[download]") && line.contains("%") {
            let parts = line.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
            if let percentStr = parts.first(where: { $0.hasSuffix("%") }),
               let percent = Double(percentStr.dropLast())
            {
                progress = min(percent / 100.0, 0.98)
                statusMessage = "Téléchargement \(Int(percent))%"
            }
        } else if line.contains("[ExtractAudio]") {
            statusMessage = "Conversion MP3..."
            progress = 0.92
        } else if line.contains("[Merger]") || line.contains("[ffmpeg]") {
            statusMessage = "Fusion des pistes..."
            progress = 0.96
        } else if line.contains("[download] Destination") {
            statusMessage = "Téléchargement en cours..."
        } else if line.contains("ERROR") {
            lastError = line
        }
    }

    nonisolated private func findYtDlp() -> String {
        findTool("yt-dlp") ?? "yt-dlp"
    }

    // Cherche un outil dans les emplacements courants + via le shell login
    nonisolated private func findTool(_ name: String) -> String? {
        let fm = FileManager.default
        let commonDirs = [
            "/opt/homebrew/bin",       // Apple Silicon Homebrew
            "/usr/local/bin",          // Intel Homebrew / manual installs
            "/usr/bin",
            "/bin",
            NSHomeDirectory() + "/.local/bin",
            NSHomeDirectory() + "/bin",
        ]
        if let direct = commonDirs.map({ "\($0)/\(name)" }).first(where: { fm.isExecutableFile(atPath: $0) }) {
            return direct
        }
        // Fallback : demander au shell (capture le PATH de l'utilisateur)
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
        proc.arguments = ["-lc", "which \(name)"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()
        try? proc.run()
        proc.waitUntilExit()
        let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (output?.isEmpty == false) ? output : nil
    }

    // Construit un PATH enrichi pour les processus enfants
    nonisolated private func buildEnv() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        let extraDirs = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
        let existing = env["PATH"] ?? ""
        let merged = (extraDirs + existing.split(separator: ":").map(String.init))
            .reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
            .joined(separator: ":")
        env["PATH"] = merged
        return env
    }
}
