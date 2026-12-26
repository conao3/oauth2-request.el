# Stage 2 independent review

Both findings survived as test defects. The pinned implementation enforces
both checks. No runtime change is warranted.

I ran all 12 ERT tests from source at d5972e6e8a1a68a39b74530fc638c7e2d0323ce4
with Emacs 30.1, oauth2 0.19 and request 0.3.3. In fresh processes I evaluated
one helper at a time with only the indicated guard omitted in memory.
All 12 passed at baseline and in each experiment, so no other test caught
either omission.

## T1 survived. Invalid values mask the header name check

The original code rejects the name first, as README.org lines 104-108
require. Removing only oauth2-request.el lines 88-90 changed the diagnostic
for all three spellings in oauth2-request-tests.el lines 102-109 to
"Invalid HTTP header value". Line 93 raises the same condition the test
expects. The separate malformed arguments test exercises value validation
but never supplies a valid value for this reserved name.

With "sample" as the value, baseline still rejected each name. Without
the guard, each case reached the nil token check and raised
`oauth2-request-token-error`, which fails the expected condition.
Use a valid string in all three cases and retain the condition assertion.

## T2 survived. The refresh stub can fail without failing the test

The input check at oauth2-request.el lines 114-115 normally runs outside
the handler. I counted calls to the unexpected dependency stub with
`:not-a-token` as its first argument. The count went from zero to one
when I omitted only that input check, retaining the refreshed object check.
Dispatch receives a URL first, so this call was to refresh.

Emacs lists `error` among the conditions of `ert-test-failed`. Line 129
therefore converts the stub failure into the token error expected at
oauth2-request-tests.el lines 171-176. Count refresh calls locally and
assert zero after `should-error`, as in the HTTPS test at lines 137-142.
Keep the dispatch stub and the production error translation.

## Scope

Both public entry points use the same validation sequence at lines 145-147.
The synchronous wrapper forces sync. The feature, group, functions, HTTPS
option and error hierarchy match the API inventory and remain unchanged.
Neither recommendation changes caller behavior.

There are no victim sleeps. The timeout argument is forwarded to a stub.
The single runtime measurement cannot establish a 1.5x gain, and the CI
notes show no measured savings. All four workflow tags match actions.lock.
No performance, workflow or lock changes qualify.
