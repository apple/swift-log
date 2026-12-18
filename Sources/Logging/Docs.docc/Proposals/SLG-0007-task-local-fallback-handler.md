# SLG-0007: Diagnose unbound task-local logging

Let applications catch missing task-local logger bindings in development and monitor them in production.

## Overview

- Proposal: SLG-0007
- Author(s): [Zach Shallbetter](https://github.com/zachshallbetter)
- Status: **Awaiting Review**
- Issue: [apple/swift-log#491](https://github.com/apple/swift-log/issues/491)
- Implementation: Pending review
- Related links:
  - [Task-local logger proposal](SLG-0006-task-local-logger.md)
  - [Application-owned fallback recipe](https://github.com/apple/swift-log/pull/552)
  - [Swift Log proposal process](Proposals.md)

### Introduction

An application can opt in at bootstrap to a Swift Log handler for events emitted by the unbound default of `Logger.current`.

### Motivation

A dependency can move logging into `Task.detached` in a patch release without changing its public API. Unless the dependency captures and rebinds the logger, the detached task loses the caller's task-local logger and its request metadata. Applications need a diagnostic they can leave enabled after migration.

The application-owned recipe in #552 uses the empty logger label to select a diagnostic handler. In local tests, both the unbound default and an explicitly bound logger with an empty label trapped in a debug build and emitted a tagged event in a release build. A bound logger with a nonempty label logged normally. Swift Log can distinguish those cases when it constructs the unbound default.

### Proposed solution

Applications can opt in at bootstrap. With the default policy, an emitted fallback event traps in debug builds and is forwarded to the app's configured logging backend in release builds with `logging.task-local-fallback=true`. An application can select either action for either build configuration. An ordinary logger keeps its existing behavior, including when its label is empty.

### Detailed design

Add a policy and two bootstrap overloads. The policy argument is required on the new overloads. Existing bootstrap calls continue to work without the diagnostic.

```swift
public struct TaskLocalFallbackPolicy: Sendable {
    public enum Action: Sendable {
        case trap
        case log
    }

    public init(debug: Action = .trap, release: Action = .log)
}

extension LoggingSystem {
    @preconcurrency
    public static func bootstrap(
        _ factory: @escaping @Sendable (String) -> any LogHandler,
        taskLocalFallback: TaskLocalFallbackPolicy
    )

    @preconcurrency
    public static func bootstrap(
        _ factory: @escaping @Sendable (String, Logger.MetadataProvider?) -> any LogHandler,
        metadataProvider: Logger.MetadataProvider?,
        taskLocalFallback: TaskLocalFallbackPolicy
    )
}
```

For the default debug and release behavior:

```swift
LoggingSystem.bootstrap(
    { label in StreamLogHandler.standardError(label: label) },
    taskLocalFallback: .init()
)
```

An application that reads its policy from configuration at startup can also opt into trapping in release builds:

```swift
LoggingSystem.bootstrap(
    { label in StreamLogHandler.standardError(label: label) },
    taskLocalFallback: .init(release: failOnMissingLogger ? .trap : .log)
)
```

Select the policy before the first read or binding of the task-local logger. That first access still constructs the process-wide default. Runtime configuration here means choosing an action at startup, including in a release binary.

Only the handler constructed for the unbound default applies the configured action. It uses the configured backend's level and metadata provider. On `.log`, it adds the marker to the original `LogEvent` and forwards that event once. Events compiled out or filtered before reaching the handler are outside the diagnostic. As with an ordinary logger, capturing and rebinding the fallback logger itself retains its handler.

Verify both actions in debug and release subprocesses, including release trapping and debug logging overrides. Check that forwarding emits one event with the marker and preserves its original metadata, error and source. Cover an explicit empty-label logger, inherited and explicitly rebound tasks, an unbound detached task, and an application using an existing bootstrap overload.

### API stability

The new bootstrap overloads are additive. The policy applies only to the unbound default handler created after an application opts in. The overload signatures and policy names are proposed for review.

### Future directions

A separate destination for fallback events could help operators route them independently. Its level and metadata provider behavior would need to be specified. A configurable marker or changing the policy after bootstrap could also be considered separately.

### Alternatives considered

- Keep the application-owned recipe in #552. Apps can customize the behavior today, but each needs its own wrapper and has to reserve the empty label.
- Expose a standalone handler wrapper. Apps could reuse its behavior with a custom factory, but the factory still receives the same empty label for the unbound default and an explicitly created empty-label logger. The proposed bootstrap overloads let Swift Log apply the policy only where it constructs the unbound default.
