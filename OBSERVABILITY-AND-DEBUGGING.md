# Banking Microservices - Debugging and Observability Setup

This repository uses Java 17, Spring Boot 2.7.18, Spring Cloud 2021.0.9, Spring Cloud Sleuth 3.1.x, Zipkin, Logback, Loki, Grafana Alloy, Grafana, and JaCoCo.

## 1. What is configured

- **Per-service logs:** each service writes readable logs to `./logs/<spring.application.name>.log` and also prints them to the console.
- **Log rotation:** a new compressed archive is created when the file rolls by date/size. Active file limit is 10 MB; retained history is 30 days (up to 1 GB).
- **Version in every line:** `[service-name@APP_VERSION]` comes from `APP_VERSION` (default `0.0.1-SNAPSHOT`).
- **Distributed correlation:** Sleuth creates a trace ID and span ID and propagates tracing context over Spring MVC/Gateway and OpenFeign calls. The IDs appear as `trace=... span=...` in each participating service's log line.
- **Zipkin:** stores and visualises traces across services. Its default local in-memory storage is temporary and is cleared when the Zipkin container is recreated.
- **Loki + Grafana Alloy + Grafana:** collects each service's file logs and provides a central search UI. Loki is configured with a 7-day local retention period.
- **Micrometer + Prometheus:** each Spring Boot module exposes `/actuator/prometheus`. Prometheus scrapes all seven local services every 15 seconds and stores metrics for 15 days.
- **HTTP latency histograms:** `http.server.requests` publishes histogram buckets so Grafana can calculate request rates and p50/p95/p99 latency.
- **JaCoCo:** generates HTML/XML coverage reports for each Maven module.
- **Actuator:** exposes local health, info, metrics, logger controls, and thread dump endpoints.

## 2. Start the observability tools

From the `Spring-Boot-Microservices-Banking-Application-main` application folder (the folder containing `docker-compose.observability.yml`):

```bash
docker compose -f docker-compose.observability.yml up -d
```

Open:

- Zipkin: http://localhost:9411
- Grafana: http://localhost:3000 (default local credentials: `admin` / `admin`; Grafana asks you to change the password)
- Loki readiness: http://localhost:3100/ready
- Prometheus: http://localhost:9090

Grafana is provisioned with Loki, Zipkin, and Prometheus data sources. Prometheus scrapes services running on your Windows/Linux host through `host.docker.internal`; the target ports are Gateway `8080`, Account `8081`, User `8082`, Sequence Generator `8083`, Transaction `8084`, Fund Transfer `8085`, and Service Registry `8761`. In Grafana, use **Explore -> Loki** and query `{job="banking-microservices"}`. Narrow to a service with `{service="account-service"}`. Search for a trace using `{service="account-service"} |= "trace=YOUR_TRACE_ID"`.


### Prometheus and Micrometer metrics

Every Maven module includes the runtime dependency `io.micrometer:micrometer-registry-prometheus`. The management configuration exposes only the Prometheus scrape endpoint in addition to the existing Actuator endpoints. The Gateway security configuration permits `/actuator/prometheus` so Prometheus can scrape it without a user token; the other Actuator endpoints are not made public by this change.

After pulling the repository, reload Maven in your IDE or rebuild each module so the new registry dependency is downloaded. Then start the services and verify these endpoints:

| Service | Metrics endpoint |
|---|---|
| API Gateway | http://localhost:8080/actuator/prometheus |
| Account Service | http://localhost:8081/actuator/prometheus |
| User Service | http://localhost:8082/actuator/prometheus |
| Sequence Generator | http://localhost:8083/actuator/prometheus |
| Transaction Service | http://localhost:8084/actuator/prometheus |
| Fund Transfer | http://localhost:8085/actuator/prometheus |
| Service Registry | http://localhost:8761/actuator/prometheus |

A service must be running for its endpoint to respond and for its target to show as **UP** in Prometheus. Open Prometheus at http://localhost:9090, then select **Status -> Targets** to see scrape health.

In Grafana, open **Explore -> Prometheus** and try:

Request rate (requests/second), grouped by application:

```promql
sum by (application) (rate(http_server_requests_seconds_count[5m]))
```

p95 HTTP response time (seconds):

```promql
histogram_quantile(
  0.95,
  sum by (le, application) (rate(http_server_requests_seconds_bucket[5m]))
)
```

5xx error rate (errors/second):

```promql
sum by (application) (rate(http_server_requests_seconds_count{status=~"5.."}[5m]))
```

JVM heap currently used (bytes):

```promql
sum by (application) (jvm_memory_used_bytes{area="heap"})
```

The Prometheus scrape config is intended for services running directly on the host. If you later run the Spring Boot services as containers, change the targets to their Docker Compose service names and ports instead of `host.docker.internal`.

## 3. Run the application services

Start the Service Registry first, then the business services, then the API Gateway. Start them from their own module directories (or configure each IntelliJ Run Configuration's **Working directory** to that module directory). This makes `./logs` land inside the service module so Alloy can collect it.

Suggested order:

1. `Service-Registry`
2. `Sequence-Generator`
3. `User-Service`
4. `Account-Service`
5. `Transaction-Service`
6. `Fund-Transfer`
7. `API-Gateway`

The existing MySQL and Keycloak instances/configuration are still required by the services. This setup does not create or migrate those infrastructure dependencies.

## 4. Configure versions and local paths

Environment variables supported by every service:

```text
APP_VERSION=0.0.1-SNAPSHOT
LOG_PATH=./logs
ZIPKIN_BASE_URL=http://localhost:9411/
TRACE_SAMPLING_PROBABILITY=1.0
HIBERNATE_BIND_LOG_LEVEL=INFO
```

Set `APP_VERSION` to a Git tag/build number, for example `1.0.0-local` or `git-abc123`. Set `TRACE_SAMPLING_PROBABILITY` to a lower value outside local learning (for example `0.1`).

To inspect SQL bind values while debugging, set `HIBERNATE_BIND_LOG_LEVEL=TRACE`. This can expose personal or financial values in logs, so leave it at `INFO` by default and do not use bind tracing with real customer data.

## 5. Read the log pattern

Example:

```text
2026-11-20 10:30:15.123 [http-nio-8081-exec-2] INFO  [account-service@0.0.1-SNAPSHOT] [trace=8b... span=3c...] [o.t.a...AccountServiceImpl] - Account closure started. accountNumber=****1234
```

- `trace` groups all spans/log lines belonging to one distributed request.
- `span` identifies one operation within that trace.
- `service@version` identifies the running service build.
- `logger` tells you which Java class wrote the line.

`trace=none` is normal for startup logs or work that was not initiated within a traced request.

## 6. JaCoCo coverage

Run tests and generate the reports from each module directory:

```bash
mvn clean verify
```

Open `target/site/jacoco/index.html` in that module. XML is at `target/site/jacoco/jacoco.xml` for CI/reporting tools. At upload time, the repository has test classes in API-Gateway, Account-Service, and Service-Registry; the other modules currently have no test classes. Their JaCoCo integration is configured, but meaningful coverage for those modules requires adding tests. Current tests are not guaranteed to meet a coverage target; the plugin reports coverage but does not fail the build on a percentage threshold.

## 7. Debugging BANK-101 with logs and traces

1. Start Zipkin/Loki/Grafana and the services.
2. In Postman, call `PUT /accounts/closure?accountNumber=...` through the gateway or directly on Account Service.
3. Copy the `trace` value from the response's Account Service log line.
4. Search the same trace in Grafana Explore and inspect the service logs together.
5. Open Zipkin and search the same trace ID to see the request span timeline.
6. Fetch the account again and compare the persisted status.

The logging statements were added without fixing BANK-101: the closure method still changes the entity status without calling `accountRepository.save(...)`. That keeps the ticket available as a debugging exercise. The log explicitly says the status changed in memory and asks you to verify it with a fresh read.

## 8. Notes and safety

- Logs deliberately avoid request DTO dumps, passwords, Keycloak credentials, and full account numbers.
- The old `UserController` password-bearing `CreateUser.toString()` log was removed.
- SQL statement logging is enabled. SQL bind-value logging is opt-in via `HIBERNATE_BIND_LOG_LEVEL=TRACE` because bind values can contain sensitive data.
- This is a local learning stack. Do not expose Zipkin, Grafana, Loki, or Actuator management endpoints publicly without authentication and network restrictions.
- Spring Cloud Sleuth is appropriate for this project's Boot 2.7 baseline. When the services are migrated to Spring Boot 3+, migrate to Micrometer Tracing rather than carrying Sleuth forward.
