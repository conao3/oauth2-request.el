# CI execution time

**0 verified wins and 0 seconds of demonstrated savings.**

[Run 51764524747](https://github.com/conao3/oauth2-request.el/actions/runs/51764524747)
covers the baseline commit. Step timestamps exclude queue time. All values
are seconds, with jobs measured from setup through completion.

| Emacs | Setup Emacs | Setup Python | Setup Keg | make test | Job |
| --- | ---: | ---: | ---: | ---: | ---: |
| 27.1 | 12 | 0 | 1 | 4 | 21 |
| 31.1 | 16 | 0 | 0 | 3 | 22 |
| snapshot | 17 | 0 | 0 | 3 | 23 |

The parallel jobs span 23 seconds and consume 66 runner-seconds.
Emacs setup accounts for 45 runner-seconds. A dependency cache could
address only part of the 10 runner-seconds spent building and testing.
No separate dependency cache or measured warm-cache benefit is evident.
Zero denotes a step within one timestamp second.

The sole workflow, test.yml, builds once per distinct Emacs version.
It has no explicit Nix or Cargo build, single-job limit or source build
of CI tools. All four action references use release tags matching actions.lock.

PR concurrency and an explicit job timeout are absent. Cancellation saves
only the remaining work of superseded runs. The ten most recent runs through
51764524747 include one PR run and no overlapping PR updates, so observed
savings from cancellation are zero. A timeout bounds stalled jobs without
speeding up successful runs. No workflow or lock update is warranted.
