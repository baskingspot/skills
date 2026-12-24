---
name: design-for-verification
description: Design software so its production behavior can be verified independently, deterministically, and cheaply, without giving up performance. Use when designing or refactoring a system, choosing module, state, or I/O boundaries, or planning a test strategy such as property-based, model-based, or deterministic simulation testing.
license: MIT
---

# Design for Verification

Design software to maximize the amount of production behavior that can be
independently, deterministically and efficiently verified, while preserving
production performance.

Prioritize correctness, simplicity, verifiability and performance, in that order.

## Architecture

- Separate independently understandable and verifiable domains into independent modules with explicit dependencies.
- Use explicit state machines when behavior depends on event history or ordering.
- Use sans-I/O when behavior depends on external operations.
- Make ownership, lifetimes, invalidation and failure semantics explicit.
- Bound resource consumption and define exhaustion behavior.
- Minimize mutable state, dependencies and unnecessary concepts.
- Make composition and interactions between components independently verifiable.

## Verification

- Exercise production behavior against independently derived expectations.
- Use property-based testing to explore input spaces.
- Use model-based testing to verify stateful behavior.
- Use deterministic simulation testing to explore interactions, timing, failures and event ordering.
- Make failures reproducible and reducible.
- Verify that tests detect the defects they are intended to prevent.

## Performance

- Design for both production performance and verification throughput.
- Make construction, execution, observation and reset inexpensive.
- Measure both independently against representative workloads.
- Evaluate alternatives empirically. Preserve correctness and fidelity.

Choose implementation techniques appropriate to the problem. Introduce only the
machinery necessary to achieve these properties.
