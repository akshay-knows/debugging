---
name: trace-debug-rca
description: Investigate a failed banking API request, correlate logs/traces/metrics, and produce a verified root cause analysis.
agent: trace-debug-rca
argument-hint: "Describe the failing API, symptom, time window, and trace ID if known"
---

# Trace, debug, and produce an RCA

Investigate this incident in the current repository using the Trace Debug RCA agent and the repository instructions.

**Incident / observed symptom:** ${input:incident:Describe what failed and what you observed}
**Affected endpoint or service:** ${input:endpoint:HTTP method + endpoint or service name}
**Time window and timezone:** ${input:timeWindow:Approximate timestamp and timezone}
**Trace ID / request ID:** ${input:traceId:Paste a trace or request ID, or leave blank}
**Expected behavior:** ${input:expected:What should have happened}
**Actual behavior:** ${input:actual:What happened instead}
**Environment:** ${input:environment:Local, test, staging, or other environment}

## Required investigation

1. Read the current service routes, configuration, relevant Java call path, and observability setup before forming a conclusion.
2. Reconstruct the request from Gateway through any downstream services and persistence layer. Confirm each hop from source code and telemetry.
3. Correlate logs by trace ID/span ID and timestamp. Inspect Zipkin spans and Loki logs where available.
4. Check Prometheus target health and available metric series before using metrics. Use histogram buckets for p95/p99 latency.
5. Inspect exceptions, timeout/retry behavior, validation, security, database transactions, and repository behavior where relevant.
6. Separate confirmed observations from hypotheses. Do not invent telemetry or claim to have accessed a dashboard, log file, service, or database that is unavailable.
7. Do not modify source code or call state-changing endpoints. Recommend the smallest safe fix and a regression test; implement only if I explicitly ask.

## Required response

Return:
- Incident summary and impact
- Confirmed request flow
- Evidence table with timestamps, service, trace/span ID, and exact source
- Root cause with confidence: Confirmed / Probable / Unconfirmed
- Contributing factors
- Recommended fix
- Regression test and non-destructive validation commands
- Prevention and remaining unknowns

Redact credentials, access tokens, passwords, full account numbers, and personal/customer data from all output.