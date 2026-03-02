import Foundation
import os

// MARK: - Types rsync

struct RsyncProgress: Sendable {
    let currentFile: String
    let fileBytesTransferred: Int64
    let filePercentage: Int
    let speed: String
    let filesTransferred: Int
}

struct RsyncResult: Sendable {
    let exitCode: Int32
    let isSuccess: Bool
    let isPartial: Bool
    let isCancelled: Bool
    let errorOutput: String
    let filesTransferred: Int
    let duration: TimeInterval
}

// MARK: - Parser sortie rsync

struct RsyncOutputParser: Sendable {
    private(set) var currentFile: String = ""
    private(set) var filesTransferred: Int = 0

    mutating func parseLine(_ raw: String) -> RsyncProgress? {
        let line = raw.replacingOccurrences(of: "\r", with: "")

        // Ligne de progression (commence par des espaces)
        if line.hasPrefix(" ") || line.hasPrefix("\t") {
            return parseProgressLine(line.trimmingCharacters(in: .whitespaces))
        }

        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }

        // --itemize-changes : fichier transfere (>f...)
        if trimmed.count > 11, trimmed.hasPrefix(">f") {
            let idx = trimmed.index(trimmed.startIndex, offsetBy: 11)
            currentFile = String(trimmed[idx...]).trimmingCharacters(in: .whitespaces)
            filesTransferred += 1
            return nil
        }

        // Ignorer les lignes systeme
        let ignore = ["sending", "sent", "total", "*deleting", "./"]
        if ignore.contains(where: { trimmed.hasPrefix($0) }) { return nil }
        if trimmed.hasSuffix("/") { return nil }

        // Nom de fichier en cours
        currentFile = trimmed
        return nil
    }

    private func parseProgressLine(_ trimmed: String) -> RsyncProgress? {
        // Format: "4456789 100%    4.12MB/s    0:00:01"
        let parts = trimmed.split(whereSeparator: { $0.isWhitespace })
        guard parts.count >= 4,
              let bytes = Int64(parts[0]),
              let percentStr = parts[1].split(separator: "%").first,
              let percent = Int(percentStr) else { return nil }

        return RsyncProgress(
            currentFile: currentFile,
            fileBytesTransferred: bytes,
            filePercentage: percent,
            speed: String(parts[2]),
            filesTransferred: filesTransferred
        )
    }
}

// MARK: - RsyncProcess

actor RsyncProcess {

    var onProgress: (@MainActor @Sendable (RsyncProgress) -> Void)?
    var onLogLine: (@MainActor @Sendable (String) -> Void)?

    private var process: Process?
    private var parser = RsyncOutputParser()

    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "BackupBuddy", category: "RsyncProcess")

    private enum Constants {
        static let rsyncPath = "/usr/bin/rsync"
        static let standardExclusions = [
            ".DS_Store", "._*", ".Spotlight-V100", ".Trashes",
            ".fseventsd", ".TemporaryItems",
        ]
    }

    func configure(
        onProgress: (@MainActor @Sendable (RsyncProgress) -> Void)?,
        onLogLine: (@MainActor @Sendable (String) -> Void)? = nil
    ) {
        self.onProgress = onProgress
        self.onLogLine = onLogLine
    }

    func run(
        sources: [String],
        destination: String,
        exclusions: [String] = [],
        useDelete: Bool = true,
        additionalArgs: [String] = []
    ) async throws -> RsyncResult {
        let startTime = Date()
        parser = RsyncOutputParser()

        let p = Process()
        process = p
        p.executableURL = URL(fileURLWithPath: Constants.rsyncPath)
        p.arguments = buildArguments(
            sources: sources,
            destination: destination,
            exclusions: exclusions,
            useDelete: useDelete,
            additionalArgs: additionalArgs
        )

        let outPipe = Pipe()
        let errPipe = Pipe()
        p.standardOutput = outPipe
        p.standardError = errPipe

        logger.info("Lancement rsync : \(p.arguments?.joined(separator: " ") ?? "", privacy: .public)")

        // Streaming stdout
        outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            guard let text = String(data: data, encoding: .utf8) else { return }
            Task { await self?.handleOutput(text) }
        }

        let exitCode: Int32 = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                p.terminationHandler = { [weak self] proc in
                    outPipe.fileHandleForReading.readabilityHandler = nil
                    let remaining = outPipe.fileHandleForReading.readDataToEndOfFile()
                    if let text = String(data: remaining, encoding: .utf8), !text.isEmpty {
                        Task { await self?.handleOutput(text) }
                    }
                    continuation.resume(returning: proc.terminationStatus)
                }
                do {
                    try p.run()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        } onCancel: {
            p.terminate()
        }

        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        let errorOutput = String(data: errData, encoding: .utf8) ?? ""
        let duration = Date().timeIntervalSince(startTime)

        let isSuccess = exitCode == 0 || exitCode == 23
        let isPartial = exitCode == 23
        let isCancelled = exitCode == -15 || exitCode == 20

        logger.info("rsync termine : code=\(exitCode), fichiers=\(self.parser.filesTransferred), duree=\(String(format: "%.1fs", duration))")

        process = nil

        return RsyncResult(
            exitCode: exitCode,
            isSuccess: isSuccess,
            isPartial: isPartial,
            isCancelled: isCancelled,
            errorOutput: errorOutput,
            filesTransferred: parser.filesTransferred,
            duration: duration
        )
    }

    func cancel() {
        process?.terminate()
        logger.info("Annulation demandee (SIGTERM)")
    }

    var isRunning: Bool { process?.isRunning ?? false }

    // MARK: - Private

    private func handleOutput(_ text: String) {
        let normalized = text.replacingOccurrences(of: "\r", with: "\n")
        for line in normalized.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            if let logLine = onLogLine {
                Task { @MainActor in logLine(trimmed) }
            }
            if let progress = parser.parseLine(line) {
                if let callback = onProgress {
                    Task { @MainActor in callback(progress) }
                }
            }
        }
    }

    private func buildArguments(
        sources: [String],
        destination: String,
        exclusions: [String],
        useDelete: Bool,
        additionalArgs: [String]
    ) -> [String] {
        var args = ["-av", "--progress", "--itemize-changes"]
        if useDelete { args.append("--delete") }

        for exclusion in Constants.standardExclusions + exclusions {
            args += ["--exclude", exclusion]
        }

        args += additionalArgs

        for source in sources {
            args.append(source.hasSuffix("/") ? source : source + "/")
        }
        args.append(destination.hasSuffix("/") ? destination : destination + "/")

        return args
    }
}
