# ReqShield — production feedback and upstream action plan

Status: **upstream candidate verified; final revision and consumer requalification open** · 2026-12-02

Baseline: all nine historical failing workload artifacts confirm ReqShield 3.3.1, Foundation 4.0.1, DBLayer 6.1.4 and Runwire 3.1 via their own packages.json. PHP 8.5 consumer baseline retained. Release target remains subject to explicit version selection; no version bump authorized by this file.

## Findings

- [ ] **REQ-001 (P1 candidate):** [import wildcard cast](https://github.com/infocyph/infbyte-app-experiment/actions/runs/45661843498/job/139376650621), [casts](https://github.com/infocyph/infbyte-app-experiment/actions/runs/45661843498/job/139376720146) Wildcard normalization/cast or unknown-field isolation failed; [cast composition](https://github.com/infocyph/infbyte-app-experiment/actions/runs/45661843498/job/139376719809). Compare documented wildcard behavior, mutable and compiled pipelines, nested typed output and unknown-field stripping; independent expected typed data, precise error paths. No manual coercion workaround in testbed.
- [ ] **REQ-002 (P2 candidate):** [sanitizers](https://github.com/infocyph/infbyte-app-experiment/actions/runs/45661843498/job/139376717610), [granular sizes](https://github.com/infocyph/infbyte-app-experiment/actions/runs/45661843498/job/139376719844), [registry](https://github.com/infocyph/infbyte-app-experiment/actions/runs/45661843498/job/139376721267). Isolate rule/sanitizer order, empty/zero/false and Unicode length/byte semantics, aliases/registry and error metadata; test compiled parity, uploads and DB-backed rules.
- [ ] **REQ-003 (P2, corrected fixture + separate candidates):** [patterns](https://github.com/infocyph/infbyte-app-experiment/actions/runs/45661843498/job/139376722328) Bengali letters-only pattern cannot include combining marks; fixture correction qualified; don't label legitimate rejection bug. [Unicode expression direct](https://github.com/infocyph/infbyte-app-experiment/actions/runs/45661843498/job/139376886688), [Unicode expression compiled](https://github.com/infocyph/infbyte-app-experiment/actions/runs/45661843498/job/139376887427) still require log/contract comparison; distinguish Unicode properties and safe regex behavior.
- [ ] **REQ-004 (P1 security regression):** nested untrusted data, limits, cancellation, hostile expressions, schema composition, locale, JSON Schema/OpenAPI, database rules with native truth, Foundation validator integration; preserve validation before DB/side effects and no cross-tenant data leakage.

## Batches
A: wildcard normalization/cast; B: sanitizer/registry/size and expressions; C: complete direct/compiled, database and import regression. No confirmed source bug until exact pipeline traced.

## Evidence and execution rules

Baseline: [run 45661843498](https://github.com/infocyph/infbyte-app-experiment/actions/runs/45661843498) (PHP 8.5, c5c5efa; 1,505/2,179 jobs passed), [run 45756151480](https://github.com/infocyph/infbyte-app-experiment/actions/runs/45756151480) (6f73868; 45/54 passed, all 14 worker types operational), [defect register](../qa/production-defect-register.md), [capability inventory](../qa/capability-coverage.md). All 22 full-run job-summary pages were screened, representative logs reviewed, and existing source-traced findings carried forward. Counts and scenario names are not root-cause counts. Exact installed versions not explicitly established below must be taken from each job's package inventory. This is an initial upstream handoff, not completed root-cause or release qualification. Do not treat an uninvestigated failure as a library defect, or absence of a confirmed finding as proof of defect-free behavior.

Follow [PHPForge engineering principles](https://github.com/infocyph/PHPForge/blob/main/resources/engineering-principles.md); use GitHub-hosted workers, one logical batch per commit, update tracker with exact source/version/job evidence. No skips, vendor edits, weakened assertions, security overrides, dependency revision pins, or automatic merge. Keep frozen 2,177 routine tuples and two native gRPC modes; add only justified regression cases. Run published-package consumer tests on PHP 8.5 and supported upstream CI versions; final full matrix after upstream releases. Keep fixture/third-party fixes separate. No upstream implementation performed in this feedback batch.

## Upstream remediation handoff — 2026-12-02

[ReqShield PR #23](https://github.com/infocyph/ReqShield/pull/23), candidate `595ebdaa6cfc08fc84bfde94fd303da05855cdb3`, passed all six upstream workflows, including [release acceptance](https://github.com/infocyph/ReqShield/actions/runs/46808683508) (420 tests / 4778 assertions; zero blocking PHPStan/Psalm findings), [native DB parity](https://github.com/infocyph/ReqShield/actions/runs/46808683312), [host RPM](https://github.com/infocyph/ReqShield/actions/runs/46808683523) versus 3.2 and 3.3.1 and [300-second persistent soak](https://github.com/infocyph/ReqShield/actions/runs/46808683553). Further hardening is in the same open PR; this certificate is specific to 595ebda, not a release or current-head certificate.

| Original job | packages.json artifact ID | Classification / follow-up |
| --- | ---: | --- |
| 139376650621 | 15046687138 | Confirmed parent cast defect in DataImport: explicit items parent retained uncast children. Upstream fixed and covered with the same payload/typed values, unknown stripping and reused mutable/compiled validation. Retest original import/DTO flow. |
| 139376720146 | 15050571995 | Leaf-only contacts schema expected implicit nested parent; preserve documented dotted result contract. Correct expected projection to explicit dotted values or declare/validate a parent when nested output is the intended contract. |
| 139376719809 | 15051125240 | Same shape mismatch for rows; retain direct + wildcard arithmetic, scalar/compound casts, unknown stripping, exception and repeated-validation assertions. |
| 139376717610 | 15049942083 | Leaf-only sanitizer fixture expected nested shape. Upstream exact dotted result test confirms direct-before-wildcard order and caller immutability. Correct expected keys, not the independent values. Upstream also fixes a separate stale-parent sanitizer defect. |
| 139376719844 | 15050701766 | Confirmed exact size numeric identity defect for 2048-byte metadata and size:2. Upstream fixed. |
| 139376721267 | 15050821838 | Resource limit correctly raised InputLimitException; fixture caught ValidationException instead. Correct the exception class and retain exact overflow assertion. |
| 139376722328 | 15050663045 | Bengali letters-only pattern rejected combining marks correctly. Correct the positive fixture or explicitly allow marks. |
| 139376886688 | 15056121654 | Same Unicode fixture mismatch in mutable expression path. Preserve native regex semantics. |
| 139376887427 | 15056331705 | Same Unicode fixture mismatch in compiled expression path. Preserve native regex semantics. |

All nine artifacts independently identify the same installed versions. Upstream further fixes native paired/pipe delimiter parsing, schema-export regex body extraction, ancestor projection, wildcard budgets/cache isolation and logical dotted-input depth. See the upstream [remediation tracker](https://github.com/infocyph/ReqShield/blob/feature/reqshield-production-remediation/docs/plans/reqshield-production-remediation.md).

**Remaining consumer work:** once a release is selected/published and the compatible dependency chain installed, correct the independent fixture mismatches separately, execute all corresponding import/cast/sanitizer/size/registry/regex jobs on PHP 8.5, then the complete frozen matrix including native gRPC. Preserve expected values, rejection paths, tenant isolation and DB side-effect boundaries. Record new packages.json inventories and actual job IDs; upstream green is not consumer certification. No fixture source, workload topology, dependency pins or assertions were changed by this documentation-only handoff.
