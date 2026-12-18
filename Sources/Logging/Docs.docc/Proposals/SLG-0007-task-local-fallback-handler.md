# SLG-0007: Diagnose unbound task-local logging

Let applications catch missing task-local logger bindings in development and monitor them in production.

## Overview

- Proposal: SLG-0007
- Author(s): [Zach Shallbetter](https://github.com/zachshallbetter)
- Status: **Awaiting Review**
- Issue: [apple/swift-log#491](https://github.com/apple/swift-log/issues/491)
- Implementation: Pending review
- Feature flag: To be decided during review
- Related links:
  - [Task-local logger proposal](SLG-0006-task-local-logger.md)
  - [Application-owned fallback recipe](https://github.com/apple/swift-log/pull/552)
  - [SwiftLog proposal process](Proposals.md)

### Introduction

An application can opt in at bootstrap to a SwiftLog handler for events emitted by the unbound default of `Logger.current`.

### Motivation

A dependency can lose task-local logger propagation in a patch release. That can strip request metadata even after an application has finished adopting task-local logging. The application needs a guard it can keep enabled and use to alert on regressions.

The recipe in #552 reserves the empty label for its fallback handler. A replay of that recipe trapped in debug and tagged events in release for both the actual fallback and an explicitly bound `Logger(label: "")`. The same replay logged normally with a named logger. SwiftLog can identify the fallback when it constructs the default logger, before the event reaches a handler.

### Proposed solution

At bootstrap, an application may opt in to trapping on fallback events in debug builds and forwarding them with a marker in release builds. The existing logging backend is the default destination. The proposal also considers letting an application supply a separate logger or handler for release fallback events. Use `logging.task-local-fallback=true` as the default marker so callers can filter or alert on those events.

The guard applies to events emitted through the fallback logger. An application can bind an ordinary logger with an empty label and use it normally. A bound logger follows the normal path, including when it is captured and explicitly rebound in a detached task.

### Detailed design

Keep the opt-in policy with bootstrap configuration. SwiftLog's task-local default construction would obtain the normal handler and metadata provider, then wrap that handler when the opt-in is enabled. Ordinary logger construction would continue to use the existing factory path. Keep the default's current one-time initialization behavior, so applications enable the guard before the first use of the task-local APIs.

The wrapper would forward handler metadata and level configuration. It would trap on an emitted fallback event in a debug build. In a release build it would set the fallback marker on the event, preserve other fields and metadata, and forward the event once to the configured destination. Forwarding should avoid resolving `Logger.current` again, which could route the event back into the guard. Events compiled out by a logging trait, or filtered before they reach the handler, remain outside this check.

Regression coverage should verify the debug trap in a subprocess and a single tagged event in release. If review includes a separate destination, test that it receives the fallback event once and that bound logger events still reach their normal backend. Other cases should include an explicit empty-label logger, inherited and explicitly rebound tasks, an unbound detached task, and an application that never opts in.

### API stability

The opt-in would be additive at bootstrap. Existing bootstrap calls, `Logger` users, and downstream `LogHandler` implementations would keep their behavior. The precise bootstrap signature, how callers supply a separate release destination, and the visibility of the wrapper are open for review.

### Future directions

Applications may want a configurable marker or a debug action that records the fallback instead of trapping. Those options can be evaluated separately after the core behavior is agreed.

### Alternatives considered

- Keep the application-owned recipe. It lets apps customize their policy today and requires each app to reserve the empty label and maintain its own wrapper.
- Expose a standalone wrapper alone. Apps could reuse the type, but they would still need to distinguish the unbound default from explicit logger creation.
