//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift Logging API open source project
//
// Copyright (c) 2026 Apple Inc. and the Swift Logging API project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of Swift Logging API project authors
//
// SPDX-License-Identifier: Apache-2.0
//
//===----------------------------------------------------------------------===//

import Testing

@testable import Logging

struct MultiplexLogHandlerMetadataProviderTest {
    @Test(arguments: [1, 2])
    func settingProviderInvokesProviderOncePerGetterAndLogCall(handlerCount: Int) {
        let stores = (0..<handlerCount).map { _ in MetadataStore() }
        let handlers = stores.map { RecordingHandler(store: $0) }
        var logger = Logger(label: "test", factory: { _ in MultiplexLogHandler(handlers) })

        let counter = InvocationCounter()
        logger.handler.metadataProvider = .init {
            let call = counter.next()
            return ["seq": "\(call)", "only-\(call)": "1"]
        }

        let provided = logger.metadataProvider?.get()
        #expect(counter.value == 1)
        #expect(provided == ["seq": "1", "only-1": "1"])

        counter.reset()
        logger.info("hello")
        #expect(counter.value == 1)
        for store in stores {
            #expect(store.recorded == [["seq": "1", "only-1": "1"]])
        }
    }

    @Test func settingProviderReplacesChildProvidersWithoutDuplicateInvocations() {
        let childCalls = InvocationCounter()
        let replacementCalls = InvocationCounter()

        let store1 = MetadataStore()
        let store2 = MetadataStore()
        var handler1 = RecordingHandler(store: store1)
        handler1.metadataProvider = .init {
            _ = childCalls.next()
            return ["child": "1"]
        }
        var handler2 = RecordingHandler(store: store2)
        handler2.metadataProvider = .init {
            _ = childCalls.next()
            return ["child": "2"]
        }

        var logger = Logger(label: "test", factory: { _ in MultiplexLogHandler([handler1, handler2]) })
        logger.handler.metadataProvider = .init {
            let call = replacementCalls.next()
            return ["seq": "\(call)"]
        }

        let provided = logger.metadataProvider?.get()
        #expect(childCalls.value == 0)
        #expect(replacementCalls.value == 1)
        #expect(provided == ["seq": "1"])

        replacementCalls.reset()
        logger.info("hello")
        #expect(childCalls.value == 0)
        #expect(replacementCalls.value == 1)
        #expect(store1.recorded == [["seq": "1"]])
        #expect(store2.recorded == [["seq": "1"]])
    }

    @Test func settingProviderOnNestedMultiplexInvokesProviderOnce() {
        let oldInnerCalls = InvocationCounter()
        let replacementCalls = InvocationCounter()

        let store1 = MetadataStore()
        let store2 = MetadataStore()
        let inner = MultiplexLogHandler(
            [RecordingHandler(store: store1), RecordingHandler(store: store2)],
            metadataProvider: .init {
                _ = oldInnerCalls.next()
                return ["old": "inner"]
            }
        )
        var logger = Logger(label: "test", factory: { _ in MultiplexLogHandler([inner]) })

        logger.handler.metadataProvider = .init {
            let call = replacementCalls.next()
            return ["seq": "\(call)", "only-\(call)": "1"]
        }

        let provided = logger.metadataProvider?.get()
        #expect(oldInnerCalls.value == 0)
        #expect(replacementCalls.value == 1)
        #expect(provided == ["seq": "1", "only-1": "1"])

        replacementCalls.reset()
        logger.info("hello")
        #expect(oldInnerCalls.value == 0)
        #expect(replacementCalls.value == 1)
        #expect(store1.recorded == [["seq": "1", "only-1": "1"]])
        #expect(store2.recorded == [["seq": "1", "only-1": "1"]])
    }

    @Test func settingNilClearsOuterAndChildProviders() {
        let childCalls = InvocationCounter()
        let outerCalls = InvocationCounter()

        let store1 = MetadataStore()
        let store2 = MetadataStore()
        var handler1 = RecordingHandler(store: store1)
        handler1.metadataProvider = .init {
            _ = childCalls.next()
            return ["child": "1"]
        }
        let handler2 = RecordingHandler(store: store2)

        let multiplex = MultiplexLogHandler(
            [handler1, handler2],
            metadataProvider: .init {
                _ = outerCalls.next()
                return ["outer": "1"]
            }
        )
        var logger = Logger(label: "test", factory: { _ in multiplex })
        logger.handler.metadataProvider = nil

        #expect(logger.metadataProvider == nil)
        logger.info("hello")
        #expect(childCalls.value == 0)
        #expect(outerCalls.value == 0)
        #expect(store1.recorded == [[:]])
        #expect(store2.recorded == [[:]])
    }

    @Test func settingProviderSkipsUnsupportedHandlerSetter() {
        let store = MetadataStore()
        var handler = MultiplexLogHandler(
            [UnsupportedProviderHandler(store: store)],
            metadataProvider: .init { ["trace-id": "old"] }
        )
        let calls = InvocationCounter()
        handler.metadataProvider = .init {
            _ = calls.next()
            return ["trace-id": "new"]
        }
        let logger = Logger(label: "test", factory: { _ in handler })

        let provided = logger.metadataProvider?.get()
        #expect(calls.value == 1)
        #expect(provided == ["trace-id": "new"])

        calls.reset()
        logger.info("hello")
        #expect(calls.value == 1)
        #expect(store.recorded.filter { $0["trace-id"] == "new" }.count == 1)
        // No debug warning about unsupported metadataProvider should have been emitted.
        #expect(store.recorded.count == 1)
    }
}

private final class InvocationCounter: @unchecked Sendable {
    private let lock = Lock()
    private var count = 0

    func next() -> Int {
        self.lock.withLock {
            self.count += 1
            return self.count
        }
    }

    func reset() {
        self.lock.withLock {
            self.count = 0
        }
    }

    var value: Int {
        self.lock.withLock { self.count }
    }
}

private final class MetadataStore: @unchecked Sendable {
    private let lock = Lock()
    private var entries: [Logger.Metadata] = []

    func append(_ metadata: Logger.Metadata) {
        self.lock.withLock { self.entries.append(metadata) }
    }

    var recorded: [Logger.Metadata] {
        self.lock.withLock { self.entries }
    }
}

private struct RecordingHandler: LogHandler {
    private let store: MetadataStore
    var logLevel: Logger.Level = .info
    var metadata: Logger.Metadata = [:]
    var metadataProvider: Logger.MetadataProvider?

    init(store: MetadataStore) {
        self.store = store
    }

    subscript(metadataKey key: String) -> Logger.Metadata.Value? {
        get { self.metadata[key] }
        set { self.metadata[key] = newValue }
    }

    func log(event: LogEvent) {
        var merged = self.metadata
        if let provided = self.metadataProvider?.get() {
            merged.merge(provided, uniquingKeysWith: { _, rhs in rhs })
        }
        if let explicit = event.metadata {
            merged.merge(explicit, uniquingKeysWith: { _, rhs in rhs })
        }
        self.store.append(merged)
    }
}

private struct UnsupportedProviderHandler: LogHandler {
    private let store: MetadataStore
    var logLevel: Logger.Level = .info
    var metadata: Logger.Metadata = [:]

    init(store: MetadataStore) {
        self.store = store
    }

    subscript(metadataKey key: String) -> Logger.Metadata.Value? {
        get { self.metadata[key] }
        set { self.metadata[key] = newValue }
    }

    func log(event: LogEvent) {
        self.store.append(event.metadata ?? [:])
    }
}
