//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift Logging API open source project
//
// Copyright (c) 2018-2019 Apple Inc. and the Swift Logging API project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of Swift Logging API project authors
//
// SPDX-License-Identifier: Apache-2.0
//
//===----------------------------------------------------------------------===//

#if canImport(Darwin)
import Darwin
#elseif os(Windows)
import CRT
#elseif canImport(Glibc)
@preconcurrency import Glibc
#elseif canImport(Android)
@preconcurrency import Android
#elseif canImport(Musl)
import Musl
#elseif canImport(WASILibc)
import WASILibc
#else
#error("Unsupported runtime")
#endif

/// Stream log handler presents log messages to STDERR or STDOUT.
///
/// This is a simple implementation of `LogHandler` that directs
/// `Logger` output to either `stderr` or `stdout` via the factory methods.
///
/// Metadata is merged in the following order:
/// 1. Metadata set on the log handler itself is used as the base metadata.
/// 2. The handler's ``metadataProvider`` is invoked, overriding any existing keys.
/// 3. The per-log-statement metadata is merged, overriding any previously set keys.
public struct StreamLogHandler: LogHandler {
    /// Creates a stream log handler that directs its output to STDOUT.
    public static func standardOutput(label: String) -> StreamLogHandler {
        StreamLogHandler(
            label: label,
            stream: StdioOutputStream.stdout,
            metadataProvider: LoggingSystem.metadataProvider
        )
    }

    /// Creates a stream log handler that directs its output to STDOUT using the metadata provider you provide.
    public static func standardOutput(label: String, metadataProvider: Logger.MetadataProvider?) -> StreamLogHandler {
        StreamLogHandler(label: label, stream: StdioOutputStream.stdout, metadataProvider: metadataProvider)
    }

    /// Creates a stream log handler that directs its output to STDERR.
    public static func standardError(label: String) -> StreamLogHandler {
        StreamLogHandler(
            label: label,
            stream: StdioOutputStream.stderr,
            metadataProvider: LoggingSystem.metadataProvider
        )
    }

    /// Creates a stream log handler that directs its output to STDERR using the metadata provider you provide.
    public static func standardError(label: String, metadataProvider: Logger.MetadataProvider?) -> StreamLogHandler {
        StreamLogHandler(label: label, stream: StdioOutputStream.stderr, metadataProvider: metadataProvider)
    }

    private let stream: any TextOutputStream & Sendable
    private let label: String

    /// Get the log level configured for this `Logger`.
    ///
    /// > Note: Changing the log level threshold for a logger only affects the instance of the `Logger` where you change it.
    /// > It is acceptable for logging backends to have some form of global log level override
    /// > that affects multiple or even all loggers. This means a change in `logLevel` to one `Logger` might in
    /// > certain cases have no effect.
    public var logLevel: Logger.Level = .info

    /// The metadata provider.
    public var metadataProvider: Logger.MetadataProvider?

    /// The precision of the timestamp written at the start of each log line.
    ///
    /// Defaults to ``TimestampPrecision/seconds``, which keeps the output format
    /// that `StreamLogHandler` has always used, for example `2025-06-01T14:03:07+0000`.
    /// Some tools parse this output, so the extra precision is opt-in rather than the default.
    ///
    /// Set it to ``TimestampPrecision/milliseconds`` to include milliseconds,
    /// for example `2025-06-01T14:03:07.042+0000`.
    ///
    /// > Note: On WASI the wall clock is only read with second precision, so
    /// > ``TimestampPrecision/milliseconds`` always prints `.000` there.
    public var timestampPrecision: TimestampPrecision = .seconds

    /// How the handler writes line feed, carriage return, and tab.
    ///
    /// Defaults to ``LineBreakHandling/escaped``, so each ``log(event:)`` call writes one line.
    /// The handler always escapes the other control characters as `\xNN`.
    public var lineBreakHandling: LineBreakHandling = .escaped {
        didSet {
            // The cached metadata string depends on this setting.
            self.prettyMetadata = self.prettify(self.metadata)
        }
    }

    private var prettyMetadata: String?
    /// Get or set the entire metadata storage as a dictionary.
    public var metadata = Logger.Metadata() {
        didSet {
            self.prettyMetadata = self.prettify(self.metadata)
        }
    }

    /// Add, change, or remove a logging metadata item.
    ///
    /// > Note: Changing the logging metadata only affects the instance of the `Logger` where you change it.
    public subscript(metadataKey metadataKey: String) -> Logger.Metadata.Value? {
        get {
            self.metadata[metadataKey]
        }
        set {
            self.metadata[metadataKey] = newValue
        }
    }

    /// Creates a ``StreamLogHandler`` that directs its output to the stream you provide,
    /// using the global metadata provider from ``LoggingSystem``.
    ///
    /// - parameters:
    ///   - label: The label for this log handler.
    ///   - stream: The stream to write log output to.
    public init(label: String, stream: any TextOutputStream & Sendable) {
        self.init(label: label, stream: stream, metadataProvider: LoggingSystem.metadataProvider)
    }

    /// Creates a ``StreamLogHandler`` that directs its output to the stream you provide,
    /// using the metadata provider you provide.
    ///
    /// - parameters:
    ///   - label: The label for this log handler.
    ///   - stream: The stream to write log output to.
    ///   - metadataProvider: The metadata provider to use, or `nil` for no provider.
    public init(label: String, stream: any TextOutputStream & Sendable, metadataProvider: Logger.MetadataProvider?) {
        self.label = label
        self.stream = stream
        self.metadataProvider = metadataProvider
    }

    /// Log a message using the log level and source that you provide.
    ///
    /// - parameters:
    ///    - event: The log event containing the level, message, metadata, and source location.
    public func log(event: LogEvent) {
        let effectiveMetadata = StreamLogHandler.prepareMetadata(
            base: self.metadata,
            provider: self.metadataProvider,
            explicit: event.metadata,
            error: event.error,
        )

        let prettyMetadata: String?
        if let effectiveMetadata = effectiveMetadata {
            prettyMetadata = self.prettify(effectiveMetadata)
        } else {
            prettyMetadata = self.prettyMetadata
        }

        let preservesLineBreaks = self.lineBreakHandling == .preserved
        let sanitizedSource = StreamLogHandler.sanitize(event.source, preservingLineBreaks: preservesLineBreaks)
        let sanitizedMessage = StreamLogHandler.sanitize(
            event.message.description,
            preservingLineBreaks: preservesLineBreaks
        )

        var stream = self.stream
        stream.write(
            "\(self.timestamp(precision: self.timestampPrecision)) \(event.level)\(self.label.isEmpty ? "" : " ")\(self.label):\(prettyMetadata.map { " \($0)" } ?? "") [\(sanitizedSource)] \(sanitizedMessage)\n"
        )
    }

    @available(*, deprecated, renamed: "log(event:)")
    public func log(
        level: Logger.Level,
        message: Logger.Message,
        metadata: Logger.Metadata?,
        source: String,
        file: String,
        function: String,
        line: UInt
    ) {
        self.log(
            event: LogEvent(
                level: level,
                message: message,
                metadata: metadata,
                source: source,
                file: file,
                function: function,
                line: line
            )
        )
    }

    internal static func prepareMetadata(
        base: Logger.Metadata,
        provider: Logger.MetadataProvider?,
        explicit: Logger.Metadata?,
        error: (any Error)?,
    ) -> Logger.Metadata? {
        var metadata = base

        let provided = provider?.get() ?? [:]

        guard !provided.isEmpty || !((explicit ?? [:]).isEmpty) || error != nil else {
            // all per-log-statement values are empty
            return nil
        }

        if !provided.isEmpty {
            metadata.merge(provided, uniquingKeysWith: { _, provided in provided })
        }

        if let explicit = explicit, !explicit.isEmpty {
            metadata.merge(explicit, uniquingKeysWith: { _, explicit in explicit })
        }

        if let error {
            metadata["error.message"] = "\(error)"
            metadata["error.type"] = "\(String(reflecting: type(of: error)))"
        }

        return metadata
    }

    private func prettify(_ metadata: Logger.Metadata) -> String? {
        if metadata.isEmpty {
            return nil
        } else {
            let preservesLineBreaks = self.lineBreakHandling == .preserved
            return metadata.lazy.sorted(by: { $0.key < $1.key })
                .map {
                    let key = StreamLogHandler.sanitize($0, preservingLineBreaks: preservesLineBreaks)
                    let value = StreamLogHandler.sanitizedDescription(of: $1, preservingLineBreaks: preservesLineBreaks)
                    return "\(key)=\(value)"
                }
                .joined(separator: " ")
        }
    }

    /// Renders a metadata value.
    ///
    /// Array and dictionary leaves are already escaped by `debugDescription`. Escaping them again would double-escape.
    private static func sanitizedDescription(of value: Logger.MetadataValue, preservingLineBreaks: Bool) -> String {
        switch value {
        case .array, .dictionary:
            return value.description
        case .string, .stringConvertible:
            return Self.sanitize(value.description, preservingLineBreaks: preservingLineBreaks)
        }
    }

    /// Escapes U+0000...U+001F and U+007F.
    ///
    /// If `preservingLineBreaks` is `true`, line feed, carriage return, and tab stay unescaped.
    private static func sanitize(_ string: String, preservingLineBreaks: Bool) -> String {
        let firstNonControl: UInt32 = 0x20
        let delete: UInt32 = 0x7F

        return string.unicodeScalars.reduce(into: "") { result, scalar in
            switch scalar {
            case "\n", "\r", "\t":
                if preservingLineBreaks {
                    result.unicodeScalars.append(scalar)
                } else {
                    result += scalar.escaped(asASCII: false)
                }
            default:
                guard scalar.value < firstNonControl || scalar.value == delete else {
                    result.unicodeScalars.append(scalar)
                    return
                }
                let hex = String(scalar.value, radix: 16, uppercase: true)
                result += hex.count == 1 ? "\\x0\(hex)" : "\\x\(hex)"
            }
        }
    }

    private func timestamp(precision: TimestampPrecision) -> String {
        var buffer = [Int8](repeating: 0, count: 255)
        var tzBuffer = [Int8](repeating: 0, count: 16)
        let milliseconds: Int
        #if os(Windows)
        // _ftime64_s gives wall-clock time with millisecond resolution.
        var timeBuffer = __timeb64()
        _ = _ftime64_s(&timeBuffer)
        var localTime = tm()
        _ = _localtime64_s(&localTime, &timeBuffer.time)
        _ = strftime(&buffer, buffer.count, "%Y-%m-%dT%H:%M:%S", &localTime)
        _ = strftime(&tzBuffer, tzBuffer.count, "%z", &localTime)
        milliseconds = Int(timeBuffer.millitm)
        #elseif canImport(WASILibc)
        // CLOCK_REALTIME isn't importable on WASI (it's a pointer-to-struct macro),
        // so fall back to time(nil), which only has second resolution.
        var timestamp = time(nil)
        guard let localTime = localtime(&timestamp) else {
            return "<unknown>"
        }
        strftime(&buffer, buffer.count, "%Y-%m-%dT%H:%M:%S", localTime)
        strftime(&tzBuffer, tzBuffer.count, "%z", localTime)
        milliseconds = 0
        #else
        var timeSpec = timespec()
        clock_gettime(CLOCK_REALTIME, &timeSpec)
        guard let localTime = localtime(&timeSpec.tv_sec) else {
            return "<unknown>"
        }
        strftime(&buffer, buffer.count, "%Y-%m-%dT%H:%M:%S", localTime)
        strftime(&tzBuffer, tzBuffer.count, "%z", localTime)
        milliseconds = Int(timeSpec.tv_nsec) / 1_000_000
        #endif
        let dateTime = buffer.withUnsafeBufferPointer {
            $0.withMemoryRebound(to: CChar.self) {
                String(cString: $0.baseAddress!)
            }
        }
        let timeZone = tzBuffer.withUnsafeBufferPointer {
            $0.withMemoryRebound(to: CChar.self) {
                String(cString: $0.baseAddress!)
            }
        }
        switch precision {
        case .seconds:
            return "\(dateTime)\(timeZone)"
        case .milliseconds:
            return "\(dateTime).\(Self.zeroPadded(milliseconds))\(timeZone)"
        }
    }

    /// Pads a millisecond value to three digits without pulling in Foundation.
    internal static func zeroPadded(_ milliseconds: Int) -> String {
        if milliseconds < 10 {
            return "00\(milliseconds)"
        } else if milliseconds < 100 {
            return "0\(milliseconds)"
        } else {
            return "\(milliseconds)"
        }
    }
}

extension StreamLogHandler {
    /// How a ``StreamLogHandler`` writes line feed, carriage return, and tab characters.
    @nonexhaustive
    public enum LineBreakHandling: Sendable, Hashable {
        /// Writes line feed, carriage return, and tab as `\n`, `\r`, and `\t`.
        case escaped

        /// Writes line feed, carriage return, and tab unchanged, so an entry can span several lines.
        ///
        /// Array and dictionary metadata values stay escaped.
        case preserved
    }
}

extension StreamLogHandler {
    /// The precision of the timestamp that a ``StreamLogHandler`` writes at the start of each log line.
    @nonexhaustive
    public enum TimestampPrecision: Sendable, Hashable {
        /// Whole seconds, for example `2025-06-01T14:03:07+0000`.
        ///
        /// This is the default, and matches the format `StreamLogHandler` has always produced.
        case seconds

        /// Milliseconds, for example `2025-06-01T14:03:07.042+0000`.
        ///
        /// > Note: On WASI the wall clock only has second resolution, so the
        /// > millisecond field is always `.000`.
        case milliseconds
    }
}

/// A wrapper to facilitate `print`-ing to stderr and stdio that
/// ensures access to the underlying `FILE` is locked to prevent
/// cross-thread interleaving of output.
internal struct StdioOutputStream: TextOutputStream, @unchecked Sendable {
    internal let flushMode: FlushMode
    private let _writeBytes: (UnsafeBufferPointer<UInt8>) -> Void
    private let _flush: () -> Void

    // Using a generic initializer lets Swift infer the concrete file-pointer type
    // at each call site from the values passed. This avoids a CFilePointer typealias
    // that cannot vary by Android API level (API 23 exposes FILE as
    // UnsafeMutablePointer<FILE>; API 24+ makes it OpaquePointer).
    internal init<F>(
        file: F,
        flushMode: FlushMode,
        lock: ((F) -> Void)?,
        unlock: ((F) -> Void)?,
        write: @escaping (UnsafeRawPointer, Int, Int, F) -> Int,
        flush: @escaping (F) -> Int32
    ) {
        self.flushMode = flushMode
        self._writeBytes = { bytes in
            lock?(file)
            defer { unlock?(file) }
            if let base = bytes.baseAddress, bytes.count > 0 {
                _ = write(base, 1, bytes.count, file)
            }
        }
        self._flush = { _ = flush(file) }
    }

    internal func write(_ string: String) {
        self.contiguousUTF8(string).withContiguousStorageIfAvailable { utf8Bytes in
            self._writeBytes(utf8Bytes)
            if case .always = self.flushMode {
                self.flush()
            }
        }!
    }

    /// Flush the underlying stream.
    internal func flush() {
        self._flush()
    }

    internal func contiguousUTF8(_ string: String) -> String.UTF8View {
        var contiguousString = string
        contiguousString.makeContiguousUTF8()
        return contiguousString.utf8
    }

    internal static let stderr: StdioOutputStream = {
        #if canImport(Darwin)
        return StdioOutputStream(
            file: Darwin.stderr,
            flushMode: .always,
            lock: flockfile,
            unlock: funlockfile,
            write: fwrite,
            flush: fflush
        )
        #elseif os(Windows)
        return StdioOutputStream(
            file: CRT.stderr,
            flushMode: .always,
            lock: _lock_file,
            unlock: _unlock_file,
            write: fwrite,
            flush: fflush
        )
        #elseif canImport(Glibc)
        #if os(FreeBSD) || os(OpenBSD)
        return StdioOutputStream(
            file: Glibc.stderr,
            flushMode: .always,
            lock: flockfile,
            unlock: funlockfile,
            write: fwrite,
            flush: fflush
        )
        #else
        return StdioOutputStream(
            file: Glibc.stderr!,
            flushMode: .always,
            lock: flockfile,
            unlock: funlockfile,
            write: fwrite,
            flush: fflush
        )
        #endif
        #elseif canImport(Android)
        return StdioOutputStream(
            file: Android.stderr,
            flushMode: .always,
            lock: flockfile,
            unlock: funlockfile,
            write: fwrite,
            flush: fflush
        )
        #elseif canImport(Musl)
        return StdioOutputStream(
            file: Musl.stderr!,
            flushMode: .always,
            lock: flockfile,
            unlock: funlockfile,
            write: fwrite,
            flush: fflush
        )
        #elseif canImport(WASILibc)
        // no file locking on WASI
        #if compiler(>=6.5)
        let file = WASILibc.stderr
        #else
        let file = WASILibc.stderr!
        #endif
        return StdioOutputStream(
            file: file,
            flushMode: .always,
            lock: nil,
            unlock: nil,
            write: fwrite,
            flush: fflush
        )
        #else
        #error("Unsupported runtime")
        #endif
    }()

    internal static let stdout: StdioOutputStream = {
        #if canImport(Darwin)
        return StdioOutputStream(
            file: Darwin.stdout,
            flushMode: .always,
            lock: flockfile,
            unlock: funlockfile,
            write: fwrite,
            flush: fflush
        )
        #elseif os(Windows)
        return StdioOutputStream(
            file: CRT.stdout,
            flushMode: .always,
            lock: _lock_file,
            unlock: _unlock_file,
            write: fwrite,
            flush: fflush
        )
        #elseif canImport(Glibc)
        #if os(FreeBSD) || os(OpenBSD)
        return StdioOutputStream(
            file: Glibc.stdout,
            flushMode: .always,
            lock: flockfile,
            unlock: funlockfile,
            write: fwrite,
            flush: fflush
        )
        #else
        return StdioOutputStream(
            file: Glibc.stdout!,
            flushMode: .always,
            lock: flockfile,
            unlock: funlockfile,
            write: fwrite,
            flush: fflush
        )
        #endif
        #elseif canImport(Android)
        return StdioOutputStream(
            file: Android.stdout,
            flushMode: .always,
            lock: flockfile,
            unlock: funlockfile,
            write: fwrite,
            flush: fflush
        )
        #elseif canImport(Musl)
        return StdioOutputStream(
            file: Musl.stdout!,
            flushMode: .always,
            lock: flockfile,
            unlock: funlockfile,
            write: fwrite,
            flush: fflush
        )
        #elseif canImport(WASILibc)
        // no file locking on WASI
        #if compiler(>=6.5)
        let file = WASILibc.stdout
        #else
        let file = WASILibc.stdout!
        #endif
        return StdioOutputStream(
            file: file,
            flushMode: .always,
            lock: nil,
            unlock: nil,
            write: fwrite,
            flush: fflush
        )
        #else
        #error("Unsupported runtime")
        #endif
    }()

    /// Defines the flushing strategy for the underlying stream.
    internal enum FlushMode {
        case undefined
        case always
    }
}
