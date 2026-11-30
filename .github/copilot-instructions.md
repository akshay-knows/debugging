# Repository instructions for GitHub Copilot

## Project identity and layout

This repository contains a Java 17 banking microservices learning/debugging project. The application source is under `Spring-Boot-Microservices-Banking-Application-main/`. Treat that directory as the application root; it contains the service modules, the observability Compose file, and the observability configuration.

The services are separate Maven projects rather than one root Maven reactor. Run Maven commands from the individual service directory, unless a verified parent build is added later.

## Technology baseline

- Java 17
- Spring Boot 2.7.18
- Spring Cloud 2021.0.9
- Spring Cloud Sleuth 3.1.x with Zipkin
- Spring MVC for the regular services and Spring Cloud Gateway for the API Gateway
- Eureka service discovery
- OpenFeign for synchronous service-to-service calls where configured
- MySQL and Spring Data JPA
- Spring Boot Actuator and Micrometer Prometheus registry
- Logback structured/correlated application log lines
- Docker Compose for the local observability infrastructure

Do not upgrade Spring Boot, Spring Cloud, Sleuth, Java, or dependency versions as part of an RCA unless the user explicitly asks for a migration. Sleuth is used because this codebase is on Spring Boot 2.7; a separate migration to Micrometer Tracing is needed when the project moves to Spring Boot 3.

## Service map

| Module | Application/service name | Local HTTP port |
|---|---|---:|
| API-Gateway | api-gateway | 8080 |
| Account-Service | account-service | 8081 |
| User-Service | user-service | 8082 |
| Sequence-Generator | sequence-generator | 8083 |
| Transaction-Service | transaction-service | 8084 |
| Fund-Transfer | fund-transfer-service | 8085 |
| Service-Registry | SERVICE-REGISTRY | 8761 |

The documented local startup order is Service-Registry, Sequence-Generator, User-Service, Account-Service, Transaction-Service, Fund-Transfer, then API-Gateway. Confirm each service's current configuration before relying on this map; do not assume a route, dependency, or port if the code disagrees.

MySQL and Keycloak are separate prerequisites. The observability Compose file does not start the business services, MySQL, or Keycloak. Local Keycloak configuration uses port 8571.

## Observability map

The Compose file is `Spring-Boot-Microservices-Banking-Application-main/docker-compose.observability.yml`. Run it from the application directory:

```powershell
docker compose -f docker-compose.observability.yml up -d
```

| Component | Purpose | Local URL |
|---|---|---|
| Grafana | Explore and visualize metrics/logs/traces | http://localhost:3000 |
| Prometheus | Scrape and store metrics | http://localhost:9090 |
| Prometheus targets | Check scrape health | http://localhost:9090/targets |
| Loki | Log storage/query API | http://localhost:3100 |
| Zipkin | Distributed trace UI | http://localhost:9411 |
| Grafana Alloy | Collect service log files | http://localhost:12345 |

Local Grafana defaults in the Compose file are admin/admin; users may be asked to change the password. Do not treat these local defaults as production credentials.

- Sleuth adds traceId/spanId to the logging MDC and propagates tracing context through supported Spring/Feign calls.
- Zipkin receives traces using `ZIPKIN_BASE_URL`, defaulting to `http://localhost:9411/` for host-run JVMs.
- Each service writes logs under its module-local `./logs` directory. Alloy tails those folders and forwards log streams to Loki.
- Prometheus scrapes `/actuator/prometheus` on ports 8080-8085 and 8761. The scrape targets use `host.docker.internal`, assuming the Java services run on the host while observability tools run in Docker.
- HTTP request histogram buckets are enabled for `http.server.requests`; use the emitted `http_server_requests_seconds_*` series for request-rate and latency analysis.
- Prometheus has a 15-day local retention setting; Loki has a 7-day local retention setting in its own configuration.
- If the services are moved into Docker containers, revisit Prometheus targets and Zipkin URLs. `localhost` inside a container means that container, not the host or another service.

## Debugging and RCA behavior

When investigating a defect or incident:

1. Establish the symptom, expected behavior, affected endpoint/service, approximate timestamp and timezone, environment, and any trace ID/request ID supplied by the user.
2. Read the current route, controller, service, Feign client, repository, entity, exception handler, security configuration, and relevant application configuration. Follow the actual call path; do not infer it from module names.
3. Correlate the same trace ID across service logs and Zipkin spans. Use span IDs to distinguish operations within a trace. Treat startup logs with no trace ID as potentially unrelated.
4. Inspect Prometheus metrics only after confirming the metric series and labels exist. Use request count/rate, status, method, URI, application, and histogram buckets when available. Do not invent latency, traffic, or availability values.
5. Verify the suspected code path and persistence behavior. For JPA, inspect transaction boundaries, entity state, repository calls, flush/commit behavior, and fresh reads before claiming that data was persisted.
6. Separate observed facts, evidence-backed conclusions, hypotheses, and unknowns. A matching timestamp alone is not proof that two events belong to the same request.
7. Produce an evidence-backed RCA before proposing a fix. Cite repository-relative file paths, class/method names, and line numbers when available.
8. Do not edit production code, alter database data, restart services, or call state-changing endpoints unless the user explicitly asks you to do so. Prefer read-only inspection and non-destructive tests.
9. When a fix is requested, keep the change minimal, add or update a regression test, run the narrowest relevant test first, then report any broader validation that was or was not completed.

Use this RCA structure:
- Incident summary
- Impact and affected components
- Timeline (with timezone)
- Evidence (logs, trace/span IDs, metrics, code references)
- Root cause
- Contributing factors
- Corrective action
- Preventive action
- Validation performed
- Confidence and remaining unknowns

## Build and validation conventions

- Run `mvn test` from the affected service module for the focused test suite.
- Run `mvn clean verify` from a service module when broader Maven verification is required.
- Do not claim a build or test passed unless you actually ran it and inspected the exit status.
- Do not run destructive database cleanup, Flyway repair/clean, Docker volume deletion, or broad data-changing scripts during diagnosis.
- Do not assume a root-level `mvn test` works; there is no confirmed root reactor build.

## Security and data handling

- Never echo passwords, OAuth client secrets, access tokens, refresh tokens, private keys, or full customer/account details in chat, logs, generated reports, or commits.
- Redact sensitive values in examples and RCA evidence. Use masked account identifiers and sanitized payloads.
- Treat all existing committed credentials as compromised if the repository is public. Identify the file and key name without reproducing the value; recommend rotation and migration to environment variables or a secret manager.
- Do not enable SQL bind-value logging or dump request DTOs containing credentials or financial/customer data.
- Do not make Actuator, Grafana, Prometheus, Loki, Zipkin, or Alloy publicly reachable as part of a local debugging change.