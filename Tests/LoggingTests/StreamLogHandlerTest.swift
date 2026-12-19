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

import Foundation
import Testing

@testable import Logging

#if canImport(Darwin)
import Darwin
#elseif os(Windows)
import WinSDK
#elseif canImport(Android)
import Android
#else
import Glibc
#endif

struct StreamLogHandlerTest {
    final class InterceptStream: TextOutputStream {
        var interceptedText: String?
        var strings = [String]()

        func write(_ string: String) {
            // This is a test implementation, a real implementation would include locking
            self.strings.append(string)
            self.interceptedText = (self.interceptedText ?? "") + string
        }
    }

    @Test func streamLogHandlerWritesToAStream() {
        let interceptStream = InterceptStream()
        let log = Logger(
            label: "test",
            factory: {
                StreamLogHandler(label: $0, stream: interceptStream)
            }
        )

        let testString = "my message is better than yours"
        log.critical("\(testString)")

        let messageSucceeded = interceptStream.interceptedText?.trimmingCharacters(in: .whitespacesAndNewlines)
            .hasSuffix(testString)

        #expect(messageSucceeded ?? false)
        #expect(interceptStream.strings.count == 1)
    }

    @Test func streamLogHandlerOutputFormat() {
        let interceptStream = InterceptStream()
        let label = "testLabel"
        let source = "testSource"
        let log = Logger(
            label: label,
            factory: {
                StreamLogHandler(label: $0, stream: interceptStream)
            }
        )

        let testString = "my message is better than yours"
        log.critical("\(testString)", source: source)

        let pattern =
            "^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}(\\+|-)\\d{4}\\s\(Logger.Level.critical)\\s\(label):\\s\\[\(source)\\]\\s\(testString)$"

        let messageSucceeded =
            interceptStream.interceptedText?.trimmingCharacters(in: .whitespacesAndNewlines).range(
                of: pattern,
                options: .regularExpression
            ) != nil

        #expect(messageSucceeded)
        #expect(interceptStream.strings.count == 1)
    }

    @Test func streamLogHandlerTimestampPrecisionDefaultsToSeconds() {
        let handler = StreamLogHandler(label: "testLabel", stream: InterceptStream())
        #expect(handler.timestampPrecision == .seconds)
    }

    @Test func streamLogHandlerOutputFormatWithMillisecondPrecision() {
        let interceptStream = InterceptStream()
        let label = "testLabel"
        let source = "testSource"
        let log = Logger(
            label: label,
            factory: {
                var handler = StreamLogHandler(label: $0, stream: interceptStream)
                handler.timestampPrecision = .milliseconds
                return handler
            }
        )

        let testString = "my message is better than yours"
        log.critical("\(testString)", source: source)

        let pattern =
            "^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}\\.\\d{3}(\\+|-)\\d{4}\\s\(Logger.Level.critical)\\s\(label):\\s\\[\(source)\\]\\s\(testString)$"

        let messageSucceeded =
            interceptStream.interceptedText?.trimmingCharacters(in: .whitespacesAndNewlines).range(
                of: pattern,
                options: .regularExpression
            ) != nil

        #expect(messageSucceeded)
        #expect(interceptStream.strings.count == 1)
    }

    @Test(arguments: [(0, "000"), (7, "007"), (42, "042"), (999, "999")])
    func streamLogHandlerMillisecondsAreZeroPadded(milliseconds: Int, expected: String) {
        #expect(StreamLogHandler.zeroPadded(milliseconds) == expected)
    }

    #if !os(Windows) && !os(WASI)
    // `localtime()` returns a static `struct tm` (shared with `gmtime()` in glibc), so a
    // timestamp built from it can pick up another thread's call. Log on this thread while
    // another thread keeps calling `gmtime()` for the epoch, and check that no line is
    // stamped 1970.
    @Test func streamLogHandlerTimestampIsNotOverwrittenByOtherThreads() {
        final class LineStream: TextOutputStream, @unchecked Sendable {
            var lines = [String]()
            func write(_ string: String) {
                self.lines.append(string)
            }
        }
        final class StopFlag: @unchecked Sendable {
            private let lock = Lock()
            private var stopped = false
            var isStopped: Bool { self.lock.withLock { self.stopped } }
            func stop() { self.lock.withLockVoid { self.stopped = true } }
        }

        let stream = LineStream()
        let log = Logger(label: "test", factory: { StreamLogHandler(label: $0, stream: stream) })
        let flag = StopFlag()
        let otherThreadDone = DispatchSemaphore(value: 0)
        Thread.detachNewThread {
            var epoch: time_t = 0
            while !flag.isStopped {
                _ = gmtime(&epoch)
            }
            otherThreadDone.signal()
        }

        for _ in 0..<20_000 {
            log.critical("hello")
        }
        flag.stop()
        otherThreadDone.wait()

        let wrong = stream.lines.filter { $0.hasPrefix("1970-") }
        #expect(
            wrong.isEmpty,
            "\(wrong.count) of \(stream.lines.count) lines have another thread's timestamp, e.g. \(wrong.first ?? "")"
        )
    }
    #endif

    @Test func streamLogHandlerOutputFormatWithEmptyLabel() {
        let interceptStream = InterceptStream()
        let source = "testSource"
        let log = Logger(
            label: "",
            factory: {
                StreamLogHandler(label: $0, stream: interceptStream)
            }
        )

        let testString = "my message is better than yours"
        log.critical("\(testString)", source: source)

        let pattern =
            "^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}(\\+|-)\\d{4}\\s\(Logger.Level.critical):\\s\\[\(source)\\]\\s\(testString)$"

        let messageSucceeded =
            interceptStream.interceptedText?.trimmingCharacters(in: .whitespacesAndNewlines).range(
                of: pattern,
                options: .regularExpression
            ) != nil

        #expect(messageSucceeded)
        #expect(interceptStream.strings.count == 1)
    }

    @Test func streamLogHandlerOutputFormatWithMetaData() {
        let interceptStream = InterceptStream()
        let label = "testLabel"
        let source = "testSource"
        let log = Logger(
            label: label,
            factory: {
                StreamLogHandler(label: $0, stream: interceptStream)
            }
        )

        let testString = "my message is better than yours"
        log.critical("\(testString)", metadata: ["test": "test"], source: source)

        let pattern =
            "^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}(\\+|-)\\d{4}\\s\(Logger.Level.critical)\\s\(label):\\stest=test\\s\\[\(source)\\]\\s\(testString)$"

        let messageSucceeded =
            interceptStream.interceptedText?.trimmingCharacters(in: .whitespacesAndNewlines).range(
                of: pattern,
                options: .regularExpression
            ) != nil

        #expect(messageSucceeded)
        #expect(interceptStream.strings.count == 1)
    }

    @Test func streamLogHandlerOutputFormatWithOrderedMetadata() {
        let interceptStream = InterceptStream()
        let log = Logger(
            label: "testLabel",
            factory: {
                StreamLogHandler(label: $0, stream: interceptStream)
            }
        )

        let testString = "my message is better than yours"
        log.critical("\(testString)", metadata: ["a": "a0", "b": "b0"])
        log.critical("\(testString)", metadata: ["b": "b1", "a": "a1"])

        #expect(interceptStream.strings.count == 2)
        guard interceptStream.strings.count == 2 else {
            Issue.record("Intercepted \(interceptStream.strings.count) logs, expected 2")
            return
        }

        #expect(interceptStream.strings[0].contains("a=a0 b=b0"), "LINES: \(interceptStream.strings[0])")
        #expect(interceptStream.strings[1].contains("a=a1 b=b1"), "LINES: \(interceptStream.strings[1])")
    }

    @Test func streamLogHandlerOutputFormatWithOrderedNestedMetadata() {
        let text = self.output {
            $0.info(
                "m",
                metadata: [
                    "http": ["status": "200", "method": "GET", "path": "/", "user_agent": "curl", "host": "a"]
                ]
            )
        }
        #expect(
            text.contains(
                "http=[\"host\": \"a\", \"method\": \"GET\", \"path\": \"/\", \"status\": \"200\", \"user_agent\": \"curl\"]"
            ),
            "output was: \(text)"
        )
    }

    @Test func streamLogHandlerWritesIncludeMetadataProviderMetadata() {
        let interceptStream = InterceptStream()
        let log = Logger(
            label: "test",
            factory: {
                StreamLogHandler(label: $0, stream: interceptStream, metadataProvider: .exampleProvider)
            }
        )

        let testString = "my message is better than yours"
        log.critical("\(testString)")

        let messageSucceeded = interceptStream.interceptedText?.trimmingCharacters(in: .whitespacesAndNewlines)
            .hasSuffix(testString)

        #expect(messageSucceeded ?? false)
        #expect(interceptStream.strings.count == 1)
        let message = interceptStream.strings.first!
        #expect(message.contains("example=example-value"), "message must contain metadata, was: \(message)")
    }

    /// Runs `body` with a logger and returns what its handler wrote.
    private func output(
        label: String = "test",
        escapeWhitespace: Bool = true,
        handlerMetadata: Logger.Metadata = [:],
        _ body: (Logger) -> Void
    ) -> String {
        let interceptStream = InterceptStream()
        let logger = Logger(
            label: label,
            factory: {
                var handler = StreamLogHandler(label: $0, stream: interceptStream, metadataProvider: nil)
                handler.metadata = handlerMetadata
                handler.escapeWhitespace = escapeWhitespace
                return handler
            }
        )
        body(logger)
        return interceptStream.interceptedText ?? ""
    }

    @Test func streamLogHandlerEscapesControlCharactersByDefault() {
        let text = self.output {
            $0.info("a\nb\tc\u{0}", metadata: ["k\ney": "v\nal", "arr": ["x\ny"]], source: "s\nrc")
        }
        #expect(text.hasSuffix("test: arr=[\"x\\ny\"] k\\ney=v\\nal [s\\nrc] a\\nb\\tc\\x00\n"), "output was: \(text)")
    }

    @Test func streamLogHandlerKeepsWhitespaceWhenEscapingIsOff() {
        let text = self.output(escapeWhitespace: false) {
            $0.info("a\nb\tc\u{0}", metadata: ["k\ney": "v\nal", "arr": ["x\ny"]], source: "s\nrc")
        }
        #expect(text.hasSuffix("test: arr=[\"x\\ny\"] k\ney=v\nal [s\nrc] a\nb\tc\\x00\n"), "output was: \(text)")
    }

    @Test func streamLogHandlerEscapesControlCharactersInLabel() {
        let text = self.output(label: "a\nb") { $0.info("m") }
        #expect(text.contains(" info a\\nb: "), "output was: \(text)")
        #expect(text.filter(\.isNewline).count == 1, "output was: \(text)")
    }

    @Test func streamLogHandlerAppliesEscapeWhitespaceToExistingMetadata() {
        let text = self.output(escapeWhitespace: false, handlerMetadata: ["key": "a\nb"]) {
            $0.info("m")
        }
        #expect(text.contains("key=a\nb"), "output was: \(text)")
    }

    @Test func stdioOutputStreamWrite() {
        self.withWriteReadFDsAndReadBuffer(flushMode: .always) { logStream, readFD, readBuffer in
            let log = Logger(
                label: "test",
                factory: {
                    StreamLogHandler(label: $0, stream: logStream)
                }
            )
            let testString = "hello\u{0} world"
            log.critical("\(testString)")

            #if os(Windows)
            let size = _read(readFD, readBuffer, 256)
            #else
            let size = read(readFD, readBuffer, 256)
            #endif

            let output = String(
                decoding: UnsafeRawBufferPointer(start: UnsafeRawPointer(readBuffer), count: numericCast(size)),
                as: UTF8.self
            )
            let expectedString = "hello\\x00 world"
            let messageSucceeded = output.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix(expectedString)
            #expect(messageSucceeded, "output was: \(output)")
        }
    }

    @Test func stdioOutputStreamFlush() {
        // flush on every statement
        self.withWriteReadFDsAndReadBuffer(flushMode: .always) { logStream, readFD, readBuffer in
            Logger(
                label: "test",
                factory: {
                    StreamLogHandler(label: $0, stream: logStream)
                }
            ).critical("test")

            #if os(Windows)
            let size = _read(readFD, readBuffer, 256)
            #else
            let size = read(readFD, readBuffer, 256)
            #endif
            #expect(size > -1, "expected flush")

            logStream.flush()

            #if os(Windows)
            let size2 = _read(readFD, readBuffer, 256)
            #else
            let size2 = read(readFD, readBuffer, 256)
            #endif
            #expect(size2 == -1, "expected no flush")
        }
        // default flushing
        self.withWriteReadFDsAndReadBuffer(flushMode: .undefined) { logStream, readFD, readBuffer in
            Logger(
                label: "test",
                factory: {
                    StreamLogHandler(label: $0, stream: logStream)
                }
            ).critical("test")

            #if os(Windows)
            let size = _read(readFD, readBuffer, 256)
            #else
            let size = read(readFD, readBuffer, 256)
            #endif
            #expect(size == -1, "expected no flush")

            logStream.flush()

            #if os(Windows)
            let size2 = _read(readFD, readBuffer, 256)
            #else
            let size2 = read(readFD, readBuffer, 256)
            #endif
            #expect(size2 > -1, "expected flush")
        }
    }

    func withWriteReadFDsAndReadBuffer(
        flushMode: StdioOutputStream.FlushMode,
        _ body: (StdioOutputStream, CInt, UnsafeMutablePointer<Int8>) -> Void
    ) {
        var fds: [Int32] = [-1, -1]
        #if os(Windows)
        fds.withUnsafeMutableBufferPointer {
            let err = _pipe($0.baseAddress, 256, _O_BINARY)
            #expect(err == 0, "_pipe failed \(err)")
        }
        guard let writeFD = _fdopen(fds[1], "w") else {
            Issue.record("Failed to open file")
            return
        }
        #else
        fds.withUnsafeMutableBufferPointer { ptr in
            let err = pipe(ptr.baseAddress!)
            #expect(err == 0, "pipe failed \(err)")
        }
        guard let writeFD = fdopen(fds[1], "w") else {
            Issue.record("Failed to open file")
            return
        }
        #endif

        let writeBuffer = UnsafeMutablePointer<Int8>.allocate(capacity: 256)
        defer {
            writeBuffer.deinitialize(count: 256)
            writeBuffer.deallocate()
        }

        var err = setvbuf(writeFD, writeBuffer, _IOFBF, 256)
        #expect(err == 0, "setvbuf failed \(err)")

        // Create the stream here while writeFD's concrete type is in scope.
        // Type inference in the generic StdioOutputStream init picks the right
        // C functions for whatever FILE representation this platform/API level uses.
        #if os(Windows)
        let stream = StdioOutputStream(
            file: writeFD,
            flushMode: flushMode,
            lock: _lock_file,
            unlock: _unlock_file,
            write: fwrite,
            flush: fflush
        )
        #else
        let stream = StdioOutputStream(
            file: writeFD,
            flushMode: flushMode,
            lock: flockfile,
            unlock: funlockfile,
            write: fwrite,
            flush: fflush
        )
        #endif

        let readFD = fds[0]
        #if os(Windows)
        let hPipe: HANDLE = HANDLE(bitPattern: _get_osfhandle(readFD))!
        #expect(hPipe != INVALID_HANDLE_VALUE)

        var dwMode: DWORD = DWORD(PIPE_NOWAIT)
        let bSucceeded = SetNamedPipeHandleState(hPipe, &dwMode, nil, nil)
        #expect(bSucceeded)
        #else
        err = fcntl(readFD, F_SETFL, fcntl(readFD, F_GETFL) | O_NONBLOCK)
        #expect(err == 0, "fcntl failed \(err)")
        #endif

        let readBuffer = UnsafeMutablePointer<Int8>.allocate(capacity: 256)
        defer {
            readBuffer.deinitialize(count: 256)
            readBuffer.deallocate()
        }

        // the actual test
        body(stream, readFD, readBuffer)

        for fd in fds {
            #if os(Windows)
            _close(fd)
            #else
            close(fd)
            #endif
        }
    }
}

// MARK: - Sendable

// used to test logging stream which requires Sendable conformance
// @unchecked Sendable since manages it own state
extension StreamLogHandlerTest.InterceptStream: @unchecked Sendable {}
