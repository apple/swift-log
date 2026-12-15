# 004: Testing code that logs

Validate what you code logs by capturing entries in memory rather than bootstrapping a process-wide backend.

## Overview

Import and use `InMemoryLogging`, which provides an `InMemoryLogHandler` that collects every emitted record into an array you can inspect.
Keep a handler you create local to each test.
Each handler that you create in a test has no shared state, so the test stays isolated is safe to run on parallel with other tests.
Don't use ``LoggingSystem/bootstrap(_:)`` in a test, it sets one process-wide backend and traps if called twice.

Add the product to your test target:

```swift
.product(name: "InMemoryLogging", package: "swift-log")
```

### Capture logs from a logger you pass in

When the code under test accepts a `Logger` (see <doc:003-AcceptingLoggers>), back it with
an `InMemoryLogHandler` and validate the results on `entries`.

The following code illustrates how to set up and validate a handler using `InMemoryLogging` to check the expected results:

```swift
import InMemoryLogging
import Logging
import Testing

struct RequestProcessor {
    func handle(id: String, logger: Logger) {
        logger.info("request received", metadata: ["request.id": "\(id)"])
    }
}

@Test
func stampsRequestID() {
    let handler = InMemoryLogHandler()
    let logger = Logger(label: "test", factory: { _ in handler })

    RequestProcessor().handle(id: "42", logger: logger)

    #expect(handler.entries.count == 1)
    #expect(handler.entries[0].message == "request received")
    #expect(handler.entries[0].metadata["request.id"] == "42")
}
```

Each `Entry` is equatable and exposes `level`, `message`, `metadata`, and `error`.
The handler log level defaults to ``Logger/Level/info``; set `handler.logLevel = .trace` before you use it to
capture lower levels.

### Capture logs from code that reads `Logger.current`

When the code you want to test reads the task-local ``Logger/current`` instead of taking a parameter, bind an `InMemoryLogHandler` for the scope of that by using ``withLogger(logLevel:handler:metadata:_:)-2pd9p``.
The handler shares its storage by reference, so the copy you hold sees what was logged.

Bind the handler for the scope of the call and validate the captured entry:

```swift
import InMemoryLogging
import Logging
import Testing

struct AnalyticsClient {
    func track(_ event: String) {
        Logger.current.info("event", metadata: ["event.name": "\(event)"])
    }
}

@Test
func tracksEvent() {
    let handler = InMemoryLogHandler()
    withLogger(handler: handler) { _ in
        AnalyticsClient().track("signup")  // calls Logger.current.info(...)
    }

    #expect(handler.entries.count == 1)
    #expect(handler.entries[0].metadata["event.name"] == "signup")
}
```

### Find unbound task-local loggers during migration

The default fallback for ``Logger/current`` asks the bootstrap factory for an empty label.
During migration, an application can reserve that label for a handler that traps in debug
builds and tags fallback events in release builds. Bootstrap before the first use of
``Logger/current``, and use nonempty labels for explicitly created loggers.

```swift
import Logging

struct TaskLocalFallbackHandler: LogHandler {
    var downstream: StreamLogHandler

    var logLevel: Logger.Level {
        get { self.downstream.logLevel }
        set { self.downstream.logLevel = newValue }
    }

    var metadata: Logger.Metadata {
        get { self.downstream.metadata }
        set { self.downstream.metadata = newValue }
    }

    var metadataProvider: Logger.MetadataProvider? {
        get { self.downstream.metadataProvider }
        set { self.downstream.metadataProvider = newValue }
    }

    subscript(metadataKey key: String) -> Logger.Metadata.Value? {
        get { self.downstream[metadataKey: key] }
        set { self.downstream[metadataKey: key] = newValue }
    }

    func log(event: LogEvent) {
        #if DEBUG
        fatalError("Logger.current was used without a bound logger")
        #else
        var event = event
        var metadata = event.metadata ?? [:]
        metadata["logging.task-local-fallback"] = "true"
        event.metadata = metadata
        self.downstream.log(event: event)
        #endif
    }
}

LoggingSystem.bootstrap { label in
    var handler = StreamLogHandler.standardError(label: label)
    if label.isEmpty {
        handler.logLevel = .trace
        return TaskLocalFallbackHandler(downstream: handler)
    }
    return handler
}
```

Use the trap when a missing binding should fail a debug test. If you want the test to
continue, forward the event in debug builds too. Choose a message and metadata key
that fit your application. In this example, release logs can be filtered for
`logging.task-local-fallback=true`. Log statements compiled out by a package trait
can't reach the handler.
