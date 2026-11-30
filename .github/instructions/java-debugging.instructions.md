---
applyTo: "**/*.java,**/pom.xml,**/application.yml,**/application.yaml,**/logback-spring.xml"
---

# Java microservices debugging rules

- Follow the actual controller -> service -> client/repository -> persistence/response path before concluding where a failure originates.
- Preserve the repository baseline: Java 17, Spring Boot 2.7.18, Spring Cloud 2021.0.9, and Sleuth 3.1.x. Do not mix Spring Boot 3 / Spring Cloud 2023+ configuration into this codebase without an explicit migration request.
- Prefer the project's existing constructor injection, service interfaces/implementations, exception handling, validation, and logging patterns. Confirm the local pattern before proposing a refactor.
- Check Feign URLs, Eureka service IDs, request/response DTOs, timeouts, error decoders, retry behavior, and trace propagation when diagnosing inter-service failures.
- For JPA issues, inspect entity mappings, repository methods, transaction boundaries, propagation, dirty checking, flush/commit, and rollback. Do not automatically prescribe `save()` without checking whether the entity is managed.
- For API failures, inspect validation, serialization, HTTP status mapping, security filters, and exception handlers.
- Keep trace IDs and span IDs in diagnostic evidence, but never log or repeat authorization headers, tokens, passwords, client secrets, full account numbers, or customer PII.
- Make no production-code or configuration edits during diagnosis unless the user explicitly requests a fix. When fixing, write a regression test and run the narrowest relevant Maven test from that service module.
- Cite exact repository-relative file paths and method names. Include line numbers only when verified against the current file.