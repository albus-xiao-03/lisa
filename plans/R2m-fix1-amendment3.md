# R2m-fix1-amendment3

## X1 cross-device DerivedData result duplication and evidence attribution

| Property | Value |
|---|---|
| Project | Lisa |
| Parent plan | R2m-fix1, Revision 17 |
| Preceding amendments | R2m-fix1-amendment1 and R2m-fix1-amendment2 |
| Amendment number | 3 |
| Date | 2026-12-16 |
| Authorization | Owner-authorized |
| Scope | R2 M1, X1 owner verification harness |
| Origin | Attempt 3, Try 5, iPad build preparation following iPhone verification |
| Classification | Harness implementation defect and incomplete cross-device evidence handling specification |
| General development | Paused |
| Owner verification | Pending successful execution after correction |

## 1. Purpose

Correct the X1 owner verification harness so that an independently verified, unchanged copy of another destination's previously recorded test result does not incorrectly prevent the first authorized build of a new destination.

The correction shall distinguish legitimate duplicate representations of known historical evidence from genuinely new, unexplained, modified, conflicting or misplaced actions.

The harness shall preserve its existing protections against evidence reuse, cross-device attribution, ambiguous actions, unauthorized rebuilds, historical evidence modification and incomplete verification.

A verified duplicate shall never provide verification credit to the destination containing the copy.

This amendment neither grants owner verification credit nor authorizes subsequent Lisa development.

## 2. Relationship to the approved plan

The approved `R2m-fix1` Revision 17 remains authoritative except where explicitly modified by this amendment.

Both preceding amendments remain effective in full.

- Amendment 1 governs repeated, byte-identical build identity records in eligible Xcode window build logs.
- Amendment 2 governs complete runtime build identity extraction and independent verification through XCTest accessibility evidence.
- Amendment 3 governs pre-existing, independently attributable duplicate test result bundles across destination-specific DerivedData directories.

These are separate evidence-handling requirements.

The affected portions of the parent plan include:

- D-78, particularly build ownership, destination binding, one-build-per-device requirements, evidence preservation, product layout and test attribution.
- Step 43a, result discovery, inventory, deduplication and attribution.
- Step 44, result ingestion and checkpoint consumption.
- Steps 47 and 49a, where relevant to destination binding and CLI isolation.
- Steps 54–55, reporting and window checkpoints.
- Steps 56–59, where relevant to redaction, evidence projection and publication.
- Section 9.2, owner execution procedure.
- Sections 12.2 and 12.7, result adjudication and publication consistency.
- A-14, Xcode's DerivedData layout and behavior.
- Existing smoke-result fixtures, particularly S8, S9 and the adverse and delayed evidence scenarios.

The existing requirement to deduplicate unchanged readable copies by action identity and content digest remains effective.

This amendment extends that requirement to a narrowly defined cross-device situation occurring before the destination's first build checkpoint.

## 3. Observed owner execution failure

### 3.1 Execution context

The failure occurred during Attempt 3, Try 5, using the Xcode-window workflow.

| Property | Observed value |
|---|---|
| Source revision | `172292f9cd09fb7c492905fb74f064f5aefa7aea` |
| Prior destination | iPhone |
| New destination | iPad |
| iPhone case | `OV-APPLE-X1-02` |
| iPad case | `OV-APPLE-X1-03` |
| Scheme | `LisaProof` |
| Mobile test plan | `X1-iOS` |
| Failed operation | iPad pre-build checkpoint |

The existing iPhone execution had established:

- Successful build attachment.
- Accepted repeated identical window build identity under Amendment 1.
- Successful strict preflight.
- Successful XCTest smoke execution.
- Successful runtime identity and attachment verification under Amendment 2.
- Recorded passing smoke evidence.
- Successful installed application comparison.
- A subsequent diagnostic import.

The owner subsequently prepared the iPad destination and configured its separate DerivedData location through the prescribed Xcode-window workflow.

Before performing the iPad Build For Testing action, the owner executed:

```sh
swift run lisa-verify report "$RUN" --before-build "$D"
```

The harness returned:

```text
Error: Run store: DerivedData already holds an action
```

### 3.2 Independently established evidence

Read-only inspection of the preserved execution files established the following.

1. The iPad device folder had been successfully prepared.
2. No iPad build checkpoint had been recorded.
3. No iPad build attachment had been recorded.
4. No iPad test checkpoint or smoke execution had been recorded.
5. The iPad DerivedData contained a test result bundle bearing the same filename as the previously recorded iPhone result.
6. The original and copied result bundles occupied distinct filesystem locations and had distinct directory identities.
7. Both bundles contained 38 regular files.
8. Recursive comparison found no differing file contents.
9. Both bundles contained the same result action identity.
10. Both computed content digests matched the digest recorded for the original iPhone smoke result.
11. The original iPhone result was associated with its recorded test checkpoint and accepted build.
12. Its recorded outcome was `passed`, its plan and attachments matched, its readability was complete, and its attribution was `app-build`.
13. The iPad DerivedData contained indexing-related application directories. No corresponding completed iPad product or test-run artifact was established in the ordinary product location.

The observed filesystem timings are consistent with the earlier test result being copied into the new DerivedData location during the destination transition.

The exact mechanism responsible for the copy remains an Apple-platform observation requiring confirmation.

The correction shall be based on independently verifiable evidence properties. It shall not depend on assuming that Xcode performed the copy.

### 3.3 Defective implementation

The observed implementation in:

```text
Harness/Sources/LisaVerifyKit/X1BundleAttribution.swift
```

performs a pre-build inspection of the destination's DerivedData.

Within `checkpoint`, it examines the relevant `Build/Products` and `Logs/Test` directories and rejects the presence of selected artifacts, including any entry ending in `.xcresult`.

The relevant predicate contains:

```swift
guard !items.contains(where: {
    $0.hasSuffix(".xctestrun") || $0.hasSuffix(".xcresult")
}),
!FileManager.default.fileExists(
    atPath: path.appendingPathComponent(
        target.configuration + "/LisaProof.app"
    ).path
)
else {
    throw VerifyError.store("DerivedData already holds an action")
}
```

This predicate treats the existence of a result bundle as sufficient evidence of an earlier destination action.

It performs no cross-device attribution or content comparison before rejecting the checkpoint.

The current implementation therefore rejects the independently attributable copy observed in Try 5.

### 3.4 Secondary implementation risk

The defect extends beyond checkpoint admission.

The existing discovery implementation evaluates inventoried result bundles against the destination currently being inspected.

A previously recorded iPhone result copied into the iPad's DerivedData may consequently be evaluated against the iPad's expected destination, product, fingerprint and build identity.

This can create an incorrect destination mismatch, unread result or unresolved action after the iPad build has been accepted.

A correction confined to the pre-build guard is incomplete.

The correction shall cover the entire lifecycle of the verified duplicate, including discovery, subsequent checkpoints, ingestion, reporting, qualification and publication.

## 4. Normative evidence classification

### 4.1 Artifact categories

The harness shall distinguish at least the following categories when inspecting a destination before its first build.

| Category | Required behavior |
|---|---|
| Ordinary supported Xcode indexing data | Preserve existing permitted behavior |
| Existing actual destination application product | Reject |
| Existing `.xctestrun` artifact | Reject |
| Verified duplicate result from another eligible destination | Admit under this amendment |
| Unattributed result bundle | Reject |
| Modified duplicate result | Reject |
| Unreadable or incomplete candidate duplicate | Reject |
| Conflicting or ambiguous result | Reject |
| Existing destination action or reservation | Preserve existing rejection |

The exception applies exclusively to verified duplicate `.xcresult` bundles satisfying every applicable requirement below.

No analogous exception is granted for application products, build logs, test-run files, receipts, installation records, preflight records or other evidence.

### 4.2 Eligible original result

A candidate duplicate may be associated only with an original result satisfying all of the following.

1. The original belongs to the same validated X1 run.
2. The original belongs to the same registered try.
3. The original belongs to the same source revision.
4. The original belongs to a different recognized physical destination.
5. The original destination has exactly one applicable accepted build.
6. The original action has a valid recorded test checkpoint association.
7. The original result was discovered and ingested before the new destination's build checkpoint.
8. The original result remains present at its validated recorded source location.
9. Its recorded filesystem identity and content remain unchanged.
10. Its action identity is complete, reliable and consistent with the recorded action.
11. Its latest applicable evaluation remains readable and passed.
12. Its destination, plan, configuration, runner, selection and required attachments match the original destination's accepted evidence.
13. Its attribution is `app-build`.
14. Its evidence history contains no unresolved contradiction, replacement, disputed association or adverse observation affecting this action.
15. Ownership can be established unambiguously from the existing evidence chain.

A previously recorded passing smoke action may be eligible while awaiting its separate installation or E-2 qualification, provided every action-attribution requirement above is satisfied.

This provision shall not waive those outstanding qualification requirements.

A failed, crashed, mismatched, unresolved, ambiguous, superseded or unverifiable action cannot supply this exception.

### 4.3 Candidate duplicate verification

The candidate duplicate shall independently satisfy all of the following.

- It exists within an allowed, validated DerivedData `Logs/Test` location of the newly prepared destination.
- It is present before the destination's first authorized build checkpoint.
- Its filesystem location passes the applicable canonical path, containment and object-type checks.
- It has a stable filesystem identity distinct from the original bundle.
- It has a complete, readable result structure.
- It contains the same reliable test action identity as the original.
- It has the same complete deterministic content digest as the original.
- Its relative file inventory and file contents agree with the verified original.
- Its independently interpreted test evidence agrees with the original action and accepted source build.
- Its required runtime and expansion attachments satisfy the existing exact comparison requirements.
- It resolves to a single eligible original action.
- It remains stable throughout verification.

Use the existing production evidence reader and attribution machinery where appropriate.

Where independent re-evaluation is required, evaluate the candidate against its proven original destination and build.

The candidate must never first create an adverse destination discovery merely because the copied source result describes another device.

Preserve the distinction between a bundle's filesystem identity and its content identity.

The existing inventory representation combines a directory identity and a content digest. Two genuine copies may have different directory identities while containing identical evidence.

Compare the appropriate content component for equality and retain both independent filesystem identities.

### 4.4 Insufficient evidence

None of the following independently establishes a legitimate duplicate:

- Matching filename.
- Matching file extension.
- Matching file size.
- Matching directory size.
- Matching file count.
- Matching timestamp.
- Matching action identity alone.
- Matching digest alone.
- Matching source commit alone.
- Matching test plan alone.
- Matching test names alone.
- Matching application bundle identifier.
- Matching visual appearance.
- A shared DerivedData project name.
- The owner's assertion that the bundle was copied.
- An assumption about Xcode's behavior.
- A passing outcome without valid action attribution.

The harness shall not infer evidence ownership from chronological proximity or directory naming.

### 4.5 Multiple candidate duplicates

The implementation shall support multiple legitimate pre-existing copies when each can be independently and unambiguously attributed under this amendment.

This includes the possibility that a later destination contains historical results from more than one previously verified destination in the same run.

Each physical copy shall retain its independent path and filesystem identity.

Multiple paths representing the same verified original action shall not multiply the action count.

If any candidate remains unexplained, ambiguous or ineligible, the pre-build checkpoint shall be refused.

A valid duplicate shall never conceal an additional invalid artifact.

## 5. Checkpoint admission and immutable recording

### 5.1 Pre-build inspection

Perform the existing setup, checkout, destination, folder ownership, preparation and outstanding-action checks before admitting any build checkpoint.

Retain all existing one-build-per-device protections.

Inspect the applicable direct and Xcode per-project DerivedData layouts.

Preserve support for ordinary indexing artifacts without allowing an actual build product to be disguised as indexing output.

Apply the duplicate verification procedure to eligible pre-existing `.xcresult` bundles.

The pre-build checkpoint may be admitted only when every relevant artifact has been resolved successfully.

### 5.2 Immutable duplicate inventory

For each admitted duplicate, persist sufficient private information to establish its identity and relationship to its original action throughout the remainder of the run.

The persisted information shall include, directly or through immutable references:

- Current run and registered try.
- Current destination.
- Original destination.
- Original accepted build identity.
- Original discovery and smoke-record identity.
- Original test checkpoint identity.
- Original action identity.
- Original canonical bundle location.
- Original filesystem identity.
- Candidate canonical bundle location.
- Candidate filesystem identity.
- Complete verified content digest.
- Applicable pre-build checkpoint.
- Verification outcome and reason.

Use the existing append-only evidence model and run lock.

The duplicate inventory shall be durably associated with the one-time build checkpoint.

An interrupted operation shall not leave an independently reusable exemption or an unrecorded admitted checkpoint.

The implementation shall remain safe after process termination and restart.

Do not store raw bundle contents in the journal when stable evidence references and digests are sufficient.

### 5.3 Atomicity and failure handling

Perform validation under the existing X1 run lock.

Protect against concurrent filesystem changes, path substitution and content changes occurring during inspection.

The harness shall fail closed if the inventory changes between verification and checkpoint admission.

An unsuccessful pre-build inspection shall not:

- Issue a successful build checkpoint.
- Consume an unused build action.
- Create a false build record.
- Create a false smoke action.
- Grant qualification credit.
- Modify the inspected artifacts.
- Leave a partial exception that authorizes a later action.

Preserve mandatory provenance observations and legitimate diagnostic evidence.

### 5.4 Existing artifact protections

The following existing safeguards remain mandatory:

- Exclusive destination preparation.
- Verified folder binding.
- Canonical path validation.
- Existing product detection.
- Existing test-run detection.
- Outstanding checkpoint protection.
- Receipt ownership.
- One build per device per try.
- Dirty or changed checkout disqualification.
- Destination-specific build attribution.
- Strict preflight.
- Installation issuance and qualification.
- Independent runtime identity verification.

The correction shall never globally disable or bypass the pre-build artifact inspection.

## 6. Discovery, ingestion and attribution

### 6.1 Persistent classification

A verified duplicate shall remain visible to the private inventory and integrity machinery.

It shall retain a distinct recorded classification identifying it as a pre-existing copy of a previously adjudicated action belonging to another destination.

It shall not be treated as:

- A new destination test action.
- An unread destination result.
- A destination failure.
- A destination mismatch.
- A destination test-plan contradiction.
- A destination smoke pass.
- A replacement for a missing destination result.
- A resolver for an earlier incident.
- Evidence that the destination was already tested.

The original action remains credited or disqualified solely through its own evidence chain.

### 6.2 Before-test inventory

The before-test inventory shall preserve the verified duplicate's path, identity and content state.

The presence of an unchanged admitted duplicate shall not interfere with identifying the unique new test result produced by the destination's own authorized test action.

Retain the existing new-path, stable-inventory, action-time, checkpoint ownership and unique-action requirements.

A copied pre-existing result cannot satisfy the requirement for a newly produced result.

### 6.3 Result discovery

Review and correct the relevant behavior in:

```text
Harness/Sources/LisaVerifyKit/X1BundleAttribution.swift
```

In particular, examine:

- `inventory`
- `checkpoint`
- `discover`
- `scan`
- `unread`
- `ingest`
- `summary`

Apply duplicate classification before an eligible copy can create a false destination-specific discovery or mismatch.

Use a consistent validated interpretation across all production consumers.

Do not implement the correction solely by filtering an existing mismatch from the final report.

Do not delete or rewrite previously recorded adverse evidence.

### 6.4 Result ingestion

For ordinary window ingestion:

```sh
swift run lisa-verify read-xcresult "$RUN" "$CASE"
```

If only unchanged admitted duplicates exist, follow the established no-new-result behavior and retain any outstanding test checkpoint.

If one genuine new destination result exists alongside unchanged admitted duplicates, evaluate the genuine result under all existing attribution rules.

For explicit result ingestion, a request targeting an already classified duplicate shall be refused as already recorded or an equivalently precise non-crediting disposition.

It shall not consume the destination's pending test checkpoint.

Preserve the existing semantics of:

- `--xcresult`
- `--no-bundle`
- `--reconcile-window-test`
- CLI ingestion.
- CLI interruption recovery.
- Direct adjudication.
- Delayed result discovery.
- Successor evidence evaluation.

### 6.5 Later arrivals

The pre-build exception shall be limited to the exact verified copies captured during the authorized pre-build inspection.

A new copy arriving after checkpoint admission shall not automatically inherit the exception.

Evaluate subsequent arrivals through the existing discovery, attribution and incident rules.

A result that genuinely belongs to another destination, appears as a new action after the baseline, or cannot be attributed safely shall remain subject to the existing mismatch and unresolved-evidence protections.

In particular, Amendment 3 shall preserve the rejection of a newly performed test against the wrong build or device.

## 7. Integrity throughout the evidence lifecycle

### 7.1 Revalidation

Revalidate each admitted duplicate and its original evidence at all relevant trust boundaries.

These include, as applicable:

- Build attachment.
- Before-test checkpoint.
- Result discovery.
- Result ingestion.
- Plain report.
- Qualification evaluation.
- Diagnostic export.
- Final-set publication.
- Published-set revalidation.
- Recovery following process interruption.

Preserve the complete set of locations captured during admission, including an allowed pre-build root that is no longer among the narrower discovery roots derived from the subsequently accepted product.

A change in the accepted build layout shall not silently remove a previously recorded copy from integrity monitoring.

Avoid repeated journal growth when revalidation establishes an unchanged state.

### 7.2 Invalidation conditions

The exception shall cease to be trustworthy if any required condition becomes unavailable or contradictory.

Examples include:

- The original bundle disappears.
- The candidate bundle disappears.
- Either bundle is replaced, even with identical content.
- Either filesystem identity changes.
- Either content digest changes.
- Either result becomes unreadable.
- A previously unavailable contradiction becomes readable.
- Action identity changes.
- Attachment contents change.
- The original action's attribution is disputed.
- A relevant path is redirected.
- Evidence ownership becomes ambiguous.

Preserve the observed discrepancy in the append-only evidence history.

A confirmed replacement, content change, disappearance or ownership contradiction shall block qualification and shall not be erased by subsequently restoring the earlier bytes.

A transient inability to read evidence shall withhold credit and follow the applicable existing recovery and successor-evidence rules.

Do not automatically classify every filesystem or tooling problem as a product failure.

### 7.3 Failure precedence

Preserve all existing genuine failure and crash precedence.

In particular:

- A valid duplicate cannot suppress an unrelated crash.
- A valid duplicate cannot suppress a failed destination test.
- A valid duplicate cannot excuse a missing required attachment.
- A valid duplicate cannot resolve a conflicting build identity.
- A valid duplicate cannot convert unresolved tooling into a pass.
- A later successful action cannot erase an established adverse observation.

### 7.4 Publication consistency

Apply the existing Section 12.7 consistency requirements to admitted duplicates and their integrity state.

Changes affecting the validity of the duplicate classification shall invalidate any dependent current publication as required by the governing publication rules.

An unchanged repeated scan shall remain idempotent.

The system shall preserve the ability to generate a redacted diagnostic describing an integrity failure even when the failure prevents qualification or final-set publication.

A blanket exception that makes all diagnostic reporting unavailable is unacceptable.

## 8. Filesystem safety and privacy

Preserve and extend the applicable production safeguards for evidence locations.

Verify that eligible bundles and their contents reside within the authorized evidence roots.

Reject unsafe filesystem representations, including relevant:

- Symbolic links.
- Path traversal.
- Redirected parent directories.
- File and directory type substitutions.
- Unsupported special files.
- Unsafe hard-link aliases.
- Ambiguous filesystem identities.
- Unstable or partially readable content.

Use deterministic content comparison that includes relative paths and complete file bytes.

The comparison shall detect additions, removals, renames and content changes.

Do not rely exclusively on size or modification time.

Do not modify the inspected application, DerivedData, result bundle or original evidence files.

Do not delete, move, rename, quarantine, truncate, rewrite or clean owner evidence to make the inspection pass.

Keep sensitive evidence metadata within the private evidence model.

Redacted output shall continue protecting:

- Absolute local paths.
- Device identifiers.
- Raw installation tokens.
- Raw action identifiers where protected.
- Signing information.
- Private result attachments.
- Other protected metadata covered by the existing redaction contract.

Use appropriately scoped aliases and safe counts for reporting the relationship between an original action and its duplicate.

## 9. Owner-facing diagnostics

Replace the generic refusal with sufficiently specific, actionable explanations where the implementation can establish the reason safely.

Distinguish at least:

- Existing application product.
- Existing test-run file.
- Verified historical result copy.
- Unattributed historical result.
- Changed or replaced result.
- Unreadable candidate.
- Conflicting source attribution.
- Unsafe evidence location.
- Existing or outstanding action.

For a successful checkpoint involving verified duplicates, report the number of admitted copies and their source destination categories.

An illustrative successful output is:

```text
Verified 1 pre-existing result copy from iphone.
No ipad action or verification credit attributed to this copy.
Pending ipad build checkpoint <checkpoint-id>
```

The wording may follow existing CLI conventions.

For an unresolved candidate, give a concise reason, indicate whether a checkpoint was issued, and explain the appropriate recovery procedure.

Do not expose protected local evidence through additional diagnostics.

Do not direct the owner to delete or clean DerivedData as a workaround.

## 10. Mandatory regression coverage

Implement executable regression verification for the following scenarios.

### 10.1 Checkpoint admission

| ID | Scenario | Expected outcome |
|---|---|---|
| AM3-01 | Fresh empty DerivedData | Admit |
| AM3-02 | Ordinary Xcode indexing data only | Admit |
| AM3-03 | Try 5 reproduction with a verified iPhone result copied into the iPad DerivedData | Admit |
| AM3-04 | Verified Mac result copied into a subsequent mobile destination | Admit |
| AM3-05 | Multiple independently verified prior-device copies | Admit without multiplying actions |
| AM3-06 | Identical evidence at distinct valid filesystem identities | Admit |
| AM3-07 | Existing actual application product | Reject |
| AM3-08 | Existing `.xctestrun` | Reject |
| AM3-09 | Valid duplicate alongside an existing application product | Reject |
| AM3-10 | Valid duplicate alongside an unexplained result | Reject |

### 10.2 Attribution and content integrity

| ID | Scenario | Expected outcome |
|---|---|---|
| AM3-11 | Matching result filename only | Reject |
| AM3-12 | Matching action identity with different content | Reject |
| AM3-13 | Matching content claim with conflicting action identity | Reject |
| AM3-14 | Matching size and timestamp with different content | Reject |
| AM3-15 | Result belonging to another run, try or revision | Reject |
| AM3-16 | Result without a recorded source checkpoint association | Reject |
| AM3-17 | Discovered but unconsumed original result | Reject |
| AM3-18 | Failed, crashed, mismatched or unresolved original action | Reject each variation |
| AM3-19 | Original source missing or replaced before admission | Reject |
| AM3-20 | Candidate with conflicting plan, destination, selection or attachment evidence | Reject each variation |
| AM3-21 | Unreadable, truncated or malformed candidate | Reject |
| AM3-22 | Ambiguous source ownership | Reject |
| AM3-23 | Same-destination historical result before its first authorized build | Reject |
| AM3-24 | Verified candidate with additional, removed, renamed or modified files | Reject each variation |

### 10.3 Filesystem and lifecycle integrity

| ID | Scenario | Expected outcome |
|---|---|---|
| AM3-25 | Symlink, redirected ancestor, unsafe hard link or special file | Reject each variation |
| AM3-26 | Candidate changes during checkpoint validation | Reject without issuing a usable checkpoint |
| AM3-27 | Original changes during checkpoint validation | Reject without issuing a usable checkpoint |
| AM3-28 | Process restart after successful duplicate admission | Preserve classification and integrity checks |
| AM3-29 | Pre-existing duplicate becomes modified after admission | Block qualification and preserve evidence |
| AM3-30 | Original disappears after admission | Block qualification |
| AM3-31 | Duplicate is replaced with byte-identical content under a new identity | Detect replacement |
| AM3-32 | Changed evidence is subsequently restored | Preserve established adverse history |
| AM3-33 | Additional duplicate arrives after checkpoint admission | No automatic pre-build exception |
| AM3-34 | Repeated unchanged scans | Idempotent result without journal growth |
| AM3-35 | Direct and per-project DerivedData layouts | Equivalent classification |
| AM3-36 | Previously inventoried copy falls outside the accepted product's narrower discovery roots | Continue integrity monitoring |

### 10.4 Smoke evidence and publication

| ID | Scenario | Expected outcome |
|---|---|---|
| AM3-37 | Only admitted copies exist during ordinary ingestion | Nothing new recorded, pending test preserved |
| AM3-38 | Explicit ingestion points to an admitted copy | Refuse without consuming the checkpoint |
| AM3-39 | One genuine passing target result alongside admitted copies | Attribute only the genuine result |
| AM3-40 | One genuine failing or crashed target result alongside admitted copies | Preserve failure or crash |
| AM3-41 | A genuine new target action executes the wrong build | Preserve evidence mismatch |
| AM3-42 | Genuine result lacks required runtime evidence | Preserve existing failure |
| AM3-43 | Multiple genuine new result candidates | Preserve existing ambiguity handling |
| AM3-44 | Missing or truncated target result alongside verified duplicates | Preserve existing absence and reconciliation semantics |
| AM3-45 | Later readable successor reveals adverse evidence | Reopen or disqualify as required |
| AM3-46 | Current final set followed by duplicate integrity change | Invalidate affected publication |
| AM3-47 | Redacted diagnostic following an integrity discrepancy | Available without leaking protected metadata |
| AM3-48 | Normal CLI execution, CLI interrupted recovery and existing prepared-folder refusal | Preserve existing behavior |
| AM3-49 | Existing Amendment 1 and Amendment 2 regression scenarios | Preserve existing outcomes |
| AM3-50 | Complete synthetic three-device execution with cross-device copied results | Correct independent device attribution and qualification |

### 10.5 Regression implementation requirements

Reproduce the Try 5 failure against the original production implementation using a controlled synthetic filesystem and evidence fixture.

The reproduction shall establish:

1. An accepted, preflight-ready iPhone build.
2. A recorded iPhone test checkpoint and passing result.
3. A distinct iPad preparation.
4. A complete copy of the iPhone result under the iPad's allowed DerivedData test directory.
5. No actual iPad build product or test-run file.
6. The original pre-build refusal.
7. Successful checkpoint admission through the corrected implementation.
8. Successful processing of a genuinely independent iPad result afterward.
9. No duplicate verification credit or false mismatch.

Exercise the actual production checkpoint, inventory, discovery, ingestion, summary, reporting and export paths wherever technically possible.

A separate implementation of the proposed algorithm tested in isolation is insufficient.

Include negative controls that demonstrate the correction would detect an overly permissive implementation, a checkpoint-only workaround, and an implementation that silently filters adverse evidence.

Exercise the relevant existing parent-plan verification scenarios, including S4–S20, destination binding, provenance, interruption, publication and redaction checks, as applicable.

Use the authorized temporary verification infrastructure under a fresh `.tmp/r2/` workspace.

Do not introduce an unauthorized permanent testing framework or additional owner-facing smoke-test methods.

Distinguish synthetic Apple tool responses and filesystem fixtures from genuine Apple-platform execution.

No synthetic result shall grant owner verification credit.

## 11. Existing owner evidence and future execution

Attempt 3, Try 5 is historical owner execution evidence.

The observed iPhone smoke result remains a recorded passing action in that try.

The iPad pre-build operation was refused before a successful build checkpoint was established.

The refusal shall not be represented as a failed iPad compilation, a failed iPad smoke test or an iPad application defect.

Preserve all historical evidence, including the original and copied result bundles.

Do not:

- Modify Try 5.
- Repair historical checkpoints.
- Transfer historical records into a corrected run.
- Reclassify historical evidence retroactively.
- Remove either result bundle.
- Reuse any historical build to claim credit for modified source.
- Execute a replacement owner verification session without authorization.

After correction, the owner shall use a fresh try associated with the corrected source revision.

Remain within Attempt 3 unless the governing owner verification procedure independently requires otherwise.

Use the next unused try number, expected to be Try 6 if it remains unused.

All three destinations shall be qualified within the same corrected run.

The corrected window workflow must support the observed cross-device duplicate scenario.

The existing `x1-cli` workflow shall remain available as an independent fallback.

Requiring the owner to abandon the documented Xcode-window workflow permanently does not satisfy this amendment.

## 12. Documentation requirements

Review and update the relevant documentation and governed development records, including:

- `Harness/docs/SETUP-APPLE.md`
- `Harness/docs/RESULTS.md`
- `Harness/README.md`, where applicable.
- `docs/DECISIONS.md`
- `docs/VERIFICATION-SCENARIOS.md`
- `R2-CHECKPOINT.md`

Document the observed cross-device result duplication behavior and its evidence limitations.

Clarify:

- How to prepare each destination.
- How a verified historical duplicate is identified.
- Which duplicate-related messages permit the owner to continue.
- Which conditions require the owner to stop.
- Whether a checkpoint has been issued.
- Why copied results cannot supply destination verification credit.
- How to preserve diagnostics.
- How to use the supported CLI fallback from a fresh destination or try.
- Why historical evidence remains separate from corrected-source verification.

Record the relevant D-78 clarification and the additional unresolved Apple-platform observation associated with A-14.

Preserve the original approved plan and both preceding amendments as historical governing documents.

Follow the existing checkpoint and verification-record conventions.

## 13. Scope exclusions

This amendment does not authorize:

- General Lisa feature development.
- Resumption of paused M3 development.
- Changes to unrelated production behavior.
- Changes to the proof application's functional features.
- Relaxation of build attribution.
- Relaxation of runtime identity verification.
- Relaxation of device coverage.
- Relaxation of failure precedence.
- Relaxation of publication safeguards.
- Modification of historical owner evidence.
- Automatic X1 acceptance.
- Changes to the pending Design A policy decisions.
- Live account or service access.
- Access to personal credentials.
- Unapproved physical-device execution.
- GitHub writes, pushes, pull requests or remote repository modification.

Any genuinely necessary change outside this scope shall be separately identified for owner review.

## 14. Completion criteria

The amendment implementation may be reported complete only when:

1. The amendment has been stored and separately recorded.
2. The observed implementation defect has been independently evaluated.
3. The original refusal has been reproduced with a controlled fixture.
4. The corrected implementation admits the independently verified duplicate scenario.
5. The complete result-attribution lifecycle preserves that classification correctly.
6. Genuine target actions remain independently attributable.
7. Negative controls demonstrate that unexplained or conflicting evidence remains blocked.
8. Integrity changes remain detectable throughout the run.
9. Publication and redaction protections remain intact.
10. Existing Amendment 1 and Amendment 2 behavior remains preserved.
11. Applicable regression verification has been completed and accurately reported.
12. Owner-facing documentation and development records have been updated.
13. Historical owner evidence has remained untouched.
14. Outstanding genuine Apple-platform verification has been explicitly identified.

Implementation completion and owner verification completion remain separate statuses.

Development-side regression verification shall not grant X1 owner verification credit.
