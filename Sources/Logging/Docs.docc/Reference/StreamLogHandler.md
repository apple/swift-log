# ``Logging/StreamLogHandler``

## Topics

### Creating a stream log handler

- ``standardOutput(label:)``
- ``standardOutput(label:metadataProvider:)``
- ``standardError(label:)``
- ``standardError(label:metadataProvider:)``
- ``init(label:stream:)``
- ``init(label:stream:metadataProvider:)``

### Sending log messages

- ``log(event:)``
- ``log(level:message:metadata:source:file:function:line:)``

### Updating metadata

- ``subscript(metadataKey:)``

### Inspecting a log handler

- ``logLevel``
- ``metadata``
- ``metadataProvider``

### Configuring the timestamp

- ``timestampPrecision``
- ``TimestampPrecision``

### Configuring whitespace

- ``controlControlWhitespaceHandling``
- ``ControlWhitespaceHandling``
