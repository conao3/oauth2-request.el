# Stage 1 audit

All 12 ERT tests pass in each of ten runs. Two tests can miss specific
regressions. Both still check useful behavior and should remain in the suite.

## T1. Header name cases also have invalid values

In oauth2-request-tests.el lines 102-109, all three case variants use a nil
value. The name and value checks in oauth2-request.el lines 88-93 signal
the same condition. In an isolated ERT run, a wrapper passed each value to
the original validator under the name Accept. The test still passed.
Use a valid string value for all three names so only the name is at issue.

## T2. A refresh call can go undetected

In oauth2-request-tests.el lines 171-176 the unexpected-call stub signals
ert-test-failed, a subtype of error. The handler at oauth2-request.el lines
117-129 translates errors to the very condition the test expects. The current
type check precedes that handler. An in-memory replacement for the helper
that called refresh inside the handler passed the test with one recorded
call. Count refresh calls in the stub and assert zero outside should-error.

## Scope and exclusions

The full review covers both package and test files, .dir-locals.el, Keg
and Makefile. No test passes unconditionally. The synchronous wrapper
forces a public option. The legacy slot serves tokens without a host cache.
The comments explain behavior or test scenarios. No redundant wrapper,
dead path, duplicated implementation, fixed sleep or runtime defect was
identified. The checks use synthetic data and leave source and tests intact.
