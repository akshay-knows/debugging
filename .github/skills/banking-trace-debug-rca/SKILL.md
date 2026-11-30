---
name: banking-trace-debug-rca
description: Investigate and root-cause failed or slow requests in this Java banking microservices repository. Use when tracing requests across the API Gateway, Eureka services, Feign clients, MySQL, Sleuth, Zipkin, Loki, Alloy, Prometheus, or Grafana.
---

# Banking Trace / Debug / RCA Skill

Use this skill when the user asks to trace a request, debug an application defect, investigate an incident, explain a failure, or produce a root cause analysis for this repository.

## First orient yourself

Read:

- `.github/copilot-instructions.md`
- `.github/agents/trace-debug-rca.agent.md`
- `Spring-Boot-Microservices-Banking-Application-main/OBSERVABILITY-AND-DEBUGGING.md`
- Relevant module `pom.xml`, `src/main/resources/application.yml`, controller, service, client, repository, entity, and exception handler files

Verify all paths and current settings before using them. The application projects live under `Spring-Boot-Microservices-Banking-Application-main/`.

## Understand the observability pipeline

```text
HTTP request
    |
    v
API Gateway (Sleuth trace/span)
    |
    v
Downstream service(s) via Eureka / Feign
    |                         |
    | logs                    | spans
    v                         v
Logback files              Zipkin
    |
    v
Grafana Alloy -> Loki

Micrometer / Actuator -> Prometheus -> Grafana
```

- Logs are written to each module's local `logs/` directory and collected by Alloy.
- Sleuth traceId/spanId values are included in log lines and sent to Zipkin.
- Prometheus scrapes `/actuator/prometheus` on local application ports 8080-8085 and 8761.
- Grafana is the common exploration interface, with Loki, Zipkin, and Prometheus datasources provisioned.
- The Compose stack is separate from the Java applications, MySQL, and Keycloak. Verify which processes are actually running before diagnosing missing telemetry.

## Evidence-gathering sequence

1. Capture the sanitized request details and the time window. Ask for trace ID/request ID if missing, but continue static code tracing without it.
2. Identify the Gateway route and target service. Follow the actual controller, service, Feign client, repository, transaction, and response path.
3. Search logs around the incident time. Prefer exact trace ID correlation over matching only timestamps or message text.
4. Search Zipkin for that trace and compare span order, service names, parent/child relationships, error tags, and duration.
5. Check Prometheus **Status -> Targets**. A target that is DOWN means the scrape could not collect metrics; it does not mean that the service has zero traffic.
6. Inspect existing HTTP metrics and histogram buckets. Example queries, only after verifying their metric/label names:

   ```promql
   sum by (application) (rate(http_server_requests_seconds_count[5m]))
   ```

   ```promql
   histogram_quantile(
     0.95,
     sum by (le, application) (rate(http_server_requests_seconds_bucket[5m]))
   )
   ```

7. For 5xx errors:

   ```promql
   sum by (application) (
     rate(http_server_requests_seconds_count{status=~"5.."}[5m])
   )
   ```

8. Map the telemetry evidence back to the exact source lines and configuration. Test alternate explanations before concluding.

## Reasoning checks

- Distinguish a Gateway-generated error from an error returned by a downstream service.
- Distinguish a timeout from an application exception and from a connection/DNS/discovery failure.
- Check whether Sleuth propagation is present across the specific HTTP/Feign client path.
- For database issues, confirm whether the transaction committed or rolled back. Understand JPA managed-entity dirty checking before asserting that `save()` was required.
- For slow requests, use span durations and histogram metrics where available; don't attribute total latency to one service without evidence.
- For missing logs, inspect Logback file path, working directory, volume mount, Alloy file match, Loki ingestion, and the selected Grafana time range.
- For missing traces, inspect Zipkin URL reachability, sampling probability, propagation, and whether the request actually crossed an instrumented service.
- For missing metrics, check registry dependency, endpoint exposure/security, Prometheus targets, scrape errors, and whether traffic has created the series.
- A time coincidence is not sufficient correlation. State when telemetry cannot prove the relationship.

## Safe operation

- Diagnosis is read-only by default.
- Do not invoke transfers, account creation/closure, or other mutating endpoints to reproduce incidents without explicit user approval.
- Do not reset databases, delete Docker volumes, run destructive Flyway commands, or restart shared infrastructure without explicit approval.
- Never expose secrets or personal/financial data. Mask customer identifiers and account numbers. Do not copy any credential value from tracked YAML or environment files into output.
- If a secret appears committed in a public repository, identify its location and recommend rotating it and moving it to environment variables or a secrets manager. Do not print the secret.
- Do not edit application code during an RCA unless the user separately asks for the fix.

## RCA output

Use the following headings:

1. Incident summary
2. Impact and affected components
3. Confirmed request flow
4. Evidence (timestamp, service, trace/span, source)
5. Root cause and confidence
6. Contributing factors
7. Recommended corrective action
8. Regression test and validation
9. Preventive action
10. Remaining unknowns

Use **Confirmed** only when direct source/telemetry evidence supports the mechanism. Use **Probable** when evidence is strong but incomplete. Use **Unconfirmed** when important evidence is missing.