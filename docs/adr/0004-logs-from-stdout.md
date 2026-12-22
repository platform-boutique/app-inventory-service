# 4. Logs are read from stdout; the OTLP log push can be switched off

Status: accepted (2026-12-22; platform decisions OB-7 and I-23).

## Context

In the cluster a node collector reads the containers' stdout and stderr. The service also pushed every record over OTLP, so each line would be stored twice. Some output was not JSON: with the collector unreachable the OpenTelemetry SDK printed its export errors through Go's standard logger, and a panic was logged without its stack and followed by the runtime's multi-line dump.

## Decision

- `OTEL_LOGS_EXPORTER=none` stops the OTLP push of the logs. Traces, metrics and profiles are not affected; unset (or `otlp`) pushes as before. Any other value gives a warning and pushes.
- Library output goes through the service's logger: the SDK's error handler and internal logger, and Go's standard `log` package. Errors of the same kind from the SDK are written once a minute; the next one carries `suppressed` with the number held back.
- An uncaught panic in `main` or in the service's own goroutines is one JSON line with a `stack` field, then exit code 2. The runtime's dump is no longer printed.

## Consequences

- What the runtime itself writes (fatal errors, `SIGQUIT`/`SIGABRT` dumps) and panics in goroutines that libraries start are still plain text; the collector has to join them.
- With the push off, a stack without a node collector shows the logs only through `docker logs` / `kubectl logs`.
- The behaviour lives in `internal/obs`, the package every Go service carries.
