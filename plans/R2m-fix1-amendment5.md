# R2m-fix1-amendment5

## X1 historical result copy disappearance and authoritative evidence preservation

| Property | Value |
|---|---|
| Project | Lisa |
| Parent plan | R2m-fix1, Revision 17 |
| Preceding amendments | R2m-fix1-amendment1 through amendment4 |
| Amendment number | 5 |
| Date | 2026-12-17 |
| Authorization | Owner-authorized |
| Scope | R2 M1, X1 owner verification harness |
| Origin | Attempt 3, Try 8, macOS verification following successful iPad and iPhone smoke execution |
| Primary affected requirement | Amendment 3, Section 7.2 |
| Related assumption | A-14 |
| Classification | Amendment specification defect and evidence lifecycle policy correction |
| General development | Paused |
| Owner verification | Pending successful execution after correction |

## 1. Purpose

Correct the evidence integrity policy introduced by Amendment 3 so that the independently established disappearance of a previously verified, non-credit-bearing historical result copy does not unnecessarily invalidate an otherwise valid owner verification run.

The correction shall preserve independent verification of authoritative original evidence, immutable action attribution, checkpoint ownership, failure precedence, destination isolation, publication consistency and all applicable security and privacy requirements.

The harness shall distinguish the evidentiary role of an original result bundle from that of a redundant historical copy.

A redundant copy shall never become necessary to establish verification credit already supported by its independently preserved authoritative original.

A disappeared copy shall never independently establish that an action succeeded, failed, did not occur or produced no result.

This amendment neither grants owner verification credit nor authorizes subsequent Lisa development.

## 2. Relationship to the approved plan and preceding amendments

The approved `R2m-fix1` Revision 17 remains authoritative except where explicitly modified by this amendment.

Amendments 1, 2 and 4 remain effective in full.

Amendment 3 remains effective except for the narrow changes explicitly authorized below.

| Amendment | Governing requirement |
|---|---|
| Amendment 1 | Repeated, byte-identical build identity records in eligible Xcode window build logs |
| Amendment 2 | Complete runtime build identity extraction and independent verification |
| Amendment 3 | Admission and attribution of independently verified historical result copies |
| Amendment 4 | Platform-specific navigation discovery and logical control verification |
| Amendment 5 | Safe handling of the disappearance of previously admitted redundant result copies |

The primary normative change applies to Amendment 3, Section 7.2.

Conforming changes are authorized where necessary in the implementation of Amendment 3's Sections 6, 7, 8, 9, 10, 12 and 14.

The affected portions of the parent plan include:

- D-78, particularly evidence ownership, destination binding and immutable action records.
- Step 43a, discovery, inventory and result attribution.
- Step 44, result ingestion and checkpoint association.
- Steps 54–55, reporting and window checkpoints.
- Steps 56–59, where applicable to evidence projection, redaction and publication.
- Section 9.2, owner execution.
- Section 9.5, recovery and diagnostic reporting.
- Section 12.2, smoke-result adjudication.
- Section 12.7, publication consistency.
- A-14, Xcode's DerivedData behavior.

The following Amendment 3 requirements remain unchanged:

- Independent verification before duplicate admission.
- Exact original action attribution.
- Same-run and same-try ownership.
- Complete content verification.
- Independent filesystem identities.
- Strict original evidence preservation.
- Prohibition against duplicate verification credit.
- Rejection of modified, replaced or conflicting copies.
- Protection against unsafe filesystem representations.
- Preservation of genuine adverse evidence.
- Existing checkpoint and publication safeguards, subject only to the explicitly defined treatment of a qualified missing copy.

## 3. Observed owner execution failure

### 3.1 Execution context

The failure occurred during Attempt 3, Try 8, using the Xcode-window workflow.

| Property | Observed value |
|---|---|
| Source revision | `bd29b84a4244e984760b92e2039d451ba95b7234` |
| First destination | iPad |
| Second destination | iPhone |
| Third destination | Mac |
| Affected case | `OV-APPLE-X1-01` |
| Application | `LisaProof` |
| Mac test plan | `X1-macOS` |
| Failed operation | Mac before-test checkpoint |

The execution had already established:

- Successful iPad build attachment.
- Successful iPad strict preflight.
- Successful physical iPad smoke execution under Amendment 4.
- Successful iPad runtime identity and test-plan expansion verification.
- Successful iPad installed application comparison.
- Imported passing iPad E-2 result.
- Successful iPhone build attachment.
- Successful iPhone strict preflight.
- Successful physical iPhone smoke execution.
- Successful iPhone runtime identity and test-plan expansion verification.
- Successful iPhone installed application comparison.
- Imported passing iPhone E-2 result.
- Successful Mac destination preparation.
- Successful admission of historical result copies under Amendment 3.
- Successful Mac build checkpoint.
- Successful Mac Build For Testing.
- Successful Mac build attachment.
- Successful Mac strict preflight verification of the application.

These observations establish the successful execution and recorded outcomes of the applicable individual actions.

They do not independently establish final X1 qualification.

### 3.2 Reported failure

During Mac strict preflight, the owner observed:

```text
mac · OV-APPLE-X1-01 · LisaProof · X1-macOS · LisaOwnerUITests-macOS · macosx · Mac · macOS
Action F0916E30-E3A · commit bd29b84a4244 · fingerprint 17ed010bd57d
ready. Installation 1 · historical result integrity unresolved
```

The subsequent command:

```sh
swift run lisa-verify report "$RUN" --before-test "$D"
```

returned:

```text
Error: Run store: result integrity unresolved. No checkpoint issued. Preserve diagnostics
```

The Mac test checkpoint was not issued.

No Mac smoke execution was established through that refused checkpoint.

### 3.3 Independently established evidence

Read-only inspection of the preserved execution records and filesystem established the following state.

| Authoritative source | Physical location | Observed integrity |
|---|---|---|
| iPad result | iPad DerivedData | Original unchanged |
| iPad result | iPhone DerivedData | Verified copy unchanged |
| iPad result | Mac DerivedData | Previously verified copy missing |
| iPhone result | iPhone DerivedData | Original unchanged |
| iPhone result | Mac DerivedData | Verified copy unchanged |

The preserved filesystem identities and complete deterministic content digests were independently compared with the recorded evidence versions.

Both authoritative original result bundles remained unchanged.

The surviving historical copies also remained unchanged.

The Mac pre-build checkpoint had admitted two historical copies, originating from the iPad and iPhone respectively.

The first recorded Mac copy, corresponding to the iPad original, subsequently became unavailable at its recorded destination path.

The later integrity audit recorded:

```text
device = mac
kind = copy-integrity
index = 0
state = invalid
reason = changed, missing or replaced result
```

The recorded integrity violation occurred during the subsequent preflight operation.

The exact time and mechanism responsible for the disappearance have not been independently established.

The observation is consistent with an externally managed DerivedData lifecycle.

The implementation shall not depend on an assumption that Xcode automatically removed the copy.

### 3.4 Existing implementation behavior

The observed implementation contains the relevant behavior in:

```text
Harness/Sources/LisaVerifyKit/X1ResultInventory.swift
Harness/Sources/LisaVerifyKit/X1ResultCopies.swift
Harness/Sources/LisaVerifyKit/X1BundleAttribution.swift
Harness/Sources/LisaVerifyKit/X1InstallationQualification.swift
```

The result inventory implementation currently groups several integrity conditions under the same issue classification.

```swift
case changed = "changed, missing or replaced result"
```

The copy auditing implementation validates both the authoritative original and the admitted copy.

The disappearance of either bundle can produce a permanent `invalid` integrity event.

The existing blocking logic preserves an earlier `invalid` event regardless of subsequent filesystem restoration.

The existing implementation subsequently:

- Withholds installation token release where the applicable integrity condition is unresolved.
- Refuses new checkpoints while the run contains a blocking copy-integrity condition.
- Prevents successful final-set publication.
- Preserves the historical invalidation.

These behaviors correctly implement the previous Amendment 3 specification.

### 3.5 Defect classification

Amendment 3, Section 7.2, explicitly treated the disappearance of an original result and the disappearance of an admitted historical copy as permanent integrity violations.

This policy imposes an unnecessary permanent availability requirement on redundant copies stored inside externally managed DerivedData locations.

The original independent test evidence can remain fully available and verifiable after such a copy disappears.

The policy therefore causes a valid owner execution to become permanently blocked even when every authoritative original remains intact and the disappeared artifact supplied no independent verification credit.

This is classified as a specification defect in Amendment 3.

The observed implementation's enforcement of the previous requirement shall not itself be classified as a failure to implement that requirement.

## 4. Authoritative evidence and redundant evidence

### 4.1 Authoritative original result

An authoritative original result is the independently attributed result bundle associated with its actual execution and qualifying evidence chain.

The authoritative original shall retain all applicable existing requirements concerning:

- Run identity.
- Registered try identity.
- Source revision.
- Destination.
- Accepted build.
- Build action.
- Product fingerprint.
- Test checkpoint.
- Test execution identity.
- Result location.
- Filesystem identity.
- Content digest.
- Runtime application identity.
- Test-plan expansion.
- Required test selection.
- Required attachments.
- Existing failure and mismatch history.

The original remains the source of evidence credit.

A historical duplicate cannot replace a missing or invalid authoritative original.

### 4.2 Redundant historical copy

A redundant historical copy is a result bundle previously admitted through Amendment 3's complete duplicate verification procedure.

It must have been established as a separate physical representation of an independently recorded original action belonging to another destination.

It shall retain a permanent relationship to its original evidence.

A redundant historical copy:

- Supplies no independent verification credit.
- Creates no additional test action.
- Creates no additional build action.
- Cannot satisfy an outstanding destination test checkpoint.
- Cannot resolve a previous test incident.
- Cannot substitute for missing mandatory evidence.
- Cannot establish an independent destination pass.
- Cannot establish installation qualification.

Its evidentiary purpose is to explain the presence of a historical artifact at a destination where it would otherwise create ambiguity.

### 4.3 Previously verified copy with confirmed absence

Introduce an explicit evidence state representing a previously verified redundant copy whose complete absence has subsequently been established under this amendment.

For the purposes of this amendment, this state is called `retired`.

The implementation may select an equivalent internal representation consistent with the existing evidence model.

Retirement means:

1. The historical copy was positively verified and admitted.
2. Its exact recorded location was subsequently confirmed to contain no result bundle or replacement object.
3. The authoritative original remains independently verified.
4. No competing or adverse evidence is concealed.
5. The historical location remains permanently recorded and monitored for the duration of the run.
6. The copy remains ineligible for verification credit.
7. Its confirmed absence alone does not block qualification.

Retirement is an append-only evidence transition.

It shall never be implemented by removing the original admission record.

The harness shall never actively delete a copy to cause this transition.

## 5. Revised Amendment 3 integrity policy

### 5.1 Explicit supersession

Amendment 3, Section 7.2, is superseded only to the extent that it requires permanent invalidation solely because a previously admitted redundant historical copy disappears.

Replace that requirement with the following rule.

> A previously admitted redundant historical result copy may become retired when its complete absence is independently and safely established, its authoritative original remains fully verifiable, its prior attribution remains valid, no adverse or conflicting observation has been established, and every applicable requirement of Amendment 5 is satisfied.

All other original and duplicate integrity requirements remain effective.

### 5.2 Required behavior

| Observed condition | Required behavior |
|---|---|
| Original and admitted copy remain unchanged | Preserve existing verified state |
| Original remains unchanged and an eligible redundant copy is confirmed absent | Record retirement |
| Original disappears | Permanently invalidate under existing requirements |
| Original is replaced | Permanently invalidate |
| Original content changes | Permanently invalidate |
| Copy is modified | Permanently invalidate |
| Copy is replaced | Permanently invalidate |
| Copy becomes partially deleted or truncated | Permanently invalidate when established |
| Copy location becomes unsafe | Preserve existing invalidation |
| Copy or source is temporarily inaccessible | Withhold credit pending valid revalidation |
| Ownership becomes disputed | Preserve existing invalidation |
| A retired copy reappears | Establish a new integrity violation |
| A retired location contains another object | Establish a new integrity violation |
| Copy disappears before admission completes | Refuse admission |
| Absence cannot be safely established | Withhold qualification |
| Existing evidence already contains a permanent invalidation | Preserve permanent invalidation |

### 5.3 No retroactive reinterpretation

This amendment applies prospectively to newly authorized verification runs using the corrected implementation.

Previously recorded permanent integrity violations shall remain permanent.

An existing historical record containing:

```text
changed, missing or replaced result
```

is insufficient to distinguish the original cause of the violation.

The corrected implementation shall not automatically reinterpret such a record as a harmless disappearance.

No replay, migration, inferred filesystem comparison or historical journal modification may convert an already recorded permanent invalidation into a retired copy.

Attempt 3, Try 8 remains historical execution evidence.

## 6. Eligibility for copy retirement

### 6.1 Mandatory prerequisites

Every retirement shall independently establish all applicable prerequisites.

1. The run is a valid, initialized X1 run.
2. The registered try and current source binding remain valid.
3. The affected destination is an authorized destination of the run.
4. The destination directory remains correctly bound.
5. The copy was admitted through Amendment 3 before the applicable destination's authorized build action.
6. Its admission was durably associated with a valid build checkpoint.
7. Its complete original identity and content digest were recorded.
8. Its independent physical identity and location were recorded.
9. It supplied no independent destination credit.
10. The original remains present at its recorded location.
11. The original filesystem identity remains unchanged.
12. The original complete content digest remains unchanged.
13. The original action, discovery record and smoke attribution remain valid.
14. The original remains independently readable and satisfies the applicable original evidence requirements.
15. No invalidation or adverse evidence has been recorded against the affected copy or original.
16. The copy's exact historical location is safely confirmed absent.
17. No unaccounted-for replacement, substitution or conflicting artifact exists.
18. The disappearance can be handled without changing the ownership or attribution of any genuine action.

Failure to establish any prerequisite shall prevent retirement.

### 6.2 Minimum required supported scenario

The corrected implementation shall support the execution scenario observed in Try 8.

Specifically:

- The original destination has an independently attributed passing smoke action.
- Its redundant copy is successfully verified during another destination's pre-build inspection.
- That destination receives an authorized build checkpoint.
- The destination's build is successfully attached.
- The admitted copy subsequently disappears before the destination's first test checkpoint.
- The original remains intact.
- The parent directory and applicable destination binding remain trustworthy.
- No destination test action or contrary result evidence exists.
- All other required evidence remains valid.

Under those conditions, the harness shall safely record the retirement and permit subsequent verification to continue.

The correction shall not require the owner to repeat the already accepted build, regenerate an installation issuance or start a new try solely because of that qualified disappearance.

### 6.3 Multiple admitted copies

Evaluate each originally admitted copy independently.

The disappearance of one eligible copy shall not invalidate another unchanged copy.

The existence of another surviving historical copy shall not be required to establish retirement.

The authoritative original is the required independent source of evidence.

A sibling copy cannot substitute for a missing authoritative original.

Support multiple independently eligible disappearances when every prerequisite is separately satisfied.

A qualifying disappearance shall never conceal:

- A modified remaining copy.
- A missing original.
- A replacement artifact.
- An unaccounted-for new result.
- A conflicting attribution.
- An unresolved integrity condition affecting another evidence object.

### 6.4 Timing and outstanding actions

Copy retirement shall apply only after successful, durable duplicate admission.

A disappearance occurring during the initial admission procedure remains subject to Amendment 3's stability and atomicity requirements.

The harness shall distinguish the following situations:

- Disappearance during initial admission.
- Disappearance after admission and before test reservation.
- Disappearance during an outstanding test action.
- Disappearance following test ingestion.
- Disappearance during publication.
- Disappearance following publication.

A qualified disappearance shall not invalidate unrelated genuine actions solely because it occurs later in the run.

For an outstanding test action, retain all original inventory, reservation, uniqueness, chronology and attribution checks.

Permit the disappearance exception only when the exact retired copy is independently identifiable and the remaining evidence establishes an unambiguous valid action delta.

If the disappearance prevents reliable association of an outstanding action, preserve the ambiguity and withhold qualification.

The harness shall never infer that an outstanding action produced no result because a historical copy disappeared.

## 7. Safe filesystem absence verification

### 7.1 Distinct integrity classifications

The current generic `changed` classification combines conditions that have materially different implications under this amendment.

Introduce sufficiently precise internal distinctions for:

- Confirmed absence of the complete recorded copy.
- Confirmed absence of an authoritative original.
- Missing parent directory.
- Missing internal bundle member.
- Changed bundle contents.
- Replaced filesystem identity.
- Changed object type.
- Unsafe path or redirected ancestor.
- Temporary access failure.
- Incomplete observation.
- Conflicting evidence.

The exact implementation representation remains subject to independent engineering judgment.

Do not treat every occurrence of the existing `Issue.changed` value as evidence of an eligible disappearance.

### 7.2 Exact absent object

Retirement requires the confirmed absence of the complete previously recorded redundant bundle at its exact recorded location.

The following are insufficient:

- A failed call to retrieve the result version.
- A failed result reader invocation.
- A failed directory enumeration.
- A failed metadata read.
- An unreadable file.
- A missing internal file.
- An invalid `Info.plist`.
- Missing attachments.
- An incomplete result database.
- An empty result directory.
- A partially deleted directory tree.
- A missing parent directory.
- An inaccessible filesystem location.
- A timeout.
- A path resolution failure.
- A generic filesystem exception.

A remaining result directory with zero files is a changed result.

A remaining result directory with missing internal members is a changed result.

Neither shall qualify for retirement.

### 7.3 Parent directory and path integrity

Before confirming the disappearance of an admitted copy, establish the integrity of its applicable location chain.

Verify, as appropriate:

- The registered try root.
- The verified destination folder.
- The destination's canonical DerivedData directory.
- The direct or per-project DerivedData location.
- The relevant `Logs/Test` directory.
- The previously recorded bundle name and relative location.

Preserve sufficient identity information during admission to detect subsequent replacement of the directories relied upon for absence verification.

Use stable filesystem identities where necessary.

A missing or substituted parent directory shall not be interpreted as proof that only the previously admitted copy disappeared.

Preserve protections against:

- Symbolic links.
- Redirected ancestors.
- Relative path traversal.
- Unsupported object types.
- Unsafe hard-link aliases.
- Directory replacement.
- Unexpected mount or filesystem transitions where detectable.
- Changes occurring during inspection.

Prefer descriptor-relative, no-follow inspection or an equivalently reliable mechanism when supported by the existing implementation environment.

The new implementation shall remain compatible with the supported Darwin and Linux verification environments.

### 7.4 Stable absence

Establish that the exact recorded location is absent through stable inspection of its trusted parent and the expected entry.

A single unsuccessful high-level existence query shall not independently authorize retirement.

Use sufficiently strong checks to establish:

- The relevant parent exists.
- The relevant parent is readable and trusted.
- The relevant parent remains the same physical directory.
- The recorded result location contains no replacement object.
- The absence is confirmed consistently across the validation operation.
- The original evidence remains stable throughout the decision.
- No contradictory filesystem observation is present.

If the object disappears, reappears or changes while being inspected, fail closed.

A transient inability to inspect the location shall retain the existing unavailable-evidence semantics until an appropriate successful revalidation.

A genuine absence shall remain distinguishable from permission denial, unsupported filesystem behavior and partial inspection.

### 7.5 No inferred deletion mechanism

The harness is required to establish the observable evidence condition.

It shall not claim to establish who deleted the copy, why the copy disappeared or which Xcode operation caused the disappearance unless independently supported by evidence.

The implementation shall not provide an owner-operated command, switch or confirmation dialog that authorizes deletion or discretionary retirement.

The harness shall never instruct the owner to delete a copy in order to recover a blocked verification run.

## 8. Independent original evidence verification

### 8.1 Mandatory original validation

Before admitting a retirement, independently revalidate the complete original evidence chain.

Preserve the existing applicable Amendment 3 checks, including:

- Same run.
- Same registered try.
- Same source revision.
- Correct original destination.
- Accepted original build.
- Original build action.
- Applicable preflight history.
- Original test checkpoint.
- Discovery identity.
- Recorded smoke action.
- Reliable test action identity.
- Original content digest.
- Original filesystem identity.
- Required plan and configuration.
- Required test selection.
- Required runtime and expansion attachments.
- Applicable failure and mismatch history.
- Absence of unresolved replacement or ownership contradictions.

The existing production result reader shall remain authoritative for the interpreted original test evidence.

Do not establish original integrity solely from the previously recorded historical digest.

The original must remain independently available and consistent with the recorded evidence.

### 8.2 Original preservation after retirement

Retirement does not reduce the future availability requirements of the authoritative original.

Continue validating the original at all relevant trust boundaries.

If an authoritative original subsequently disappears, changes, becomes disputed or is replaced, apply the existing original evidence integrity policy.

A previous retirement shall never excuse a later original evidence failure.

A surviving redundant copy shall never automatically become the new authoritative original.

### 8.3 Original temporarily unavailable

If the authoritative original cannot be fully evaluated because a necessary tool or supported environment is temporarily unavailable:

- Preserve the observed condition.
- Withhold qualification where required.
- Permit the existing valid recovery procedure after access is restored.
- Do not finalize a new retirement without the required independent original verification.
- Do not convert a transient tool failure into a verified absence.
- Do not allow a simultaneous confirmed integrity violation to disappear behind the tool failure.

A temporary inability to verify the original cannot independently establish either original loss or successful retirement.

## 9. Immutable evidence lifecycle

### 9.1 Permanent admission history

Preserve the original duplicate admission record.

A successful retirement shall append a distinct evidence transition referring unambiguously to the admitted copy.

Retain sufficient information to establish:

- The original admission checkpoint.
- The admitted copy index or equivalent unambiguous identity.
- Original destination.
- Current destination.
- The applicable run and try.
- Original action ownership.
- Recorded copy identity.
- Recorded content digest.
- Recorded canonical path or immutable private reference.
- Applicable trusted parent identity.
- Original revalidation outcome.
- Absence verification outcome.
- Decision reason.
- Decision time.
- Relevant execution state.

Use existing private evidence references where sufficient.

Avoid unnecessary replication of protected evidence metadata.

### 9.2 Required state semantics

The implementation shall provide distinct semantics equivalent to the following states.

| State | Meaning | Qualification effect |
|---|---|---|
| `verified` | Admitted copy remains present and valid | No independent block |
| `unavailable` | Required evidence cannot currently be established | Withhold applicable credit |
| `retired` | Eligible copy confirmed absent with authoritative evidence preserved | No independent block |
| `invalid` | Confirmed integrity violation | Preserve permanent block |

Additional internal states may be introduced when necessary to maintain atomicity or distinguish pending verification.

The state representation shall preserve the distinction between:

- A historical copy that remains present.
- A historical copy that has been conclusively retired.
- An unresolved observation requiring further investigation.
- A permanent integrity violation.

A retired copy shall never be described as currently present and verified.

### 9.3 Permanent invalidation precedence

An existing confirmed permanent integrity violation remains authoritative.

The following transitions are prohibited:

```text
invalid → verified
invalid → retired
invalid → unavailable → verified
invalid → unavailable → retired
```

A confirmed adverse observation shall not be erased by a subsequent successful read, restoration of matching bytes or reconstruction of a missing result.

Preserve invalidation across process restarts and subsequent verification operations.

### 9.4 Retirement persistence

A successfully retired copy shall remain retired throughout subsequent valid observations of its continued absence.

The retired location shall remain permanently reserved in the private evidence history for that run.

Repeated audits shall not create redundant retirement records.

An unavailable observation following retirement shall not erase the earlier retirement history.

When access is restored, the harness shall recover only the appropriate previously established state after all applicable evidence checks.

### 9.5 Reappearance

A previously retired location becoming occupied again constitutes an integrity discrepancy.

This includes:

- A byte-identical recreation of the earlier copy.
- A different result with the same name.
- A new genuine test result written at the retired location.
- A directory with incomplete content.
- A regular file.
- A symbolic link.
- Another unsupported filesystem object.
- An apparent restoration of the earlier filesystem identity.

A reappearance shall never automatically resume the former verified-copy classification.

The retired location shall not be treated as a fresh unused location.

Preserve any newly discovered genuine failure, crash, mismatch or other relevant evidence independently.

Do not conceal the contents of a reappearing artifact merely because its path previously belonged to a duplicate.

A confirmed reappearance shall preserve the resulting permanent integrity violation.

### 9.6 Atomicity and restart safety

Perform integrity decisions under the existing X1 run lock.

A retirement operation shall remain safe during:

- Process interruption.
- Concurrent filesystem updates.
- Partial journal writes.
- Tool failure.
- Subsequent report execution.
- Restart of the verification process.

An interrupted or incomplete retirement shall not authorize an action that would otherwise be blocked.

Maintain the existing append-only evidence model.

Ensure repeated successful audits are idempotent.

Do not continuously modify the evidence generation when all observable evidence remains unchanged.

## 10. Integration with the existing audit implementation

### 10.1 Full and filesystem-only audits

The current implementation includes both full result audits and filesystem-only audits.

Inspect their actual invocation order throughout the production implementation.

A filesystem-only audit may establish filesystem observations within its available evidence.

It shall not independently complete a retirement requiring unavailable original result interpretation.

It shall also avoid permanently classifying a potentially eligible complete copy disappearance as generic corruption before the full audit has an opportunity to perform the required checks.

Where necessary, persist or propagate a non-credit-bearing, blocking pending condition until a full audit establishes the correct classification.

Ensure a subsequent full audit can safely complete the decision.

A confirmed unsafe representation, replacement or modification shall retain its existing adverse treatment.

### 10.2 Required audit boundaries

Apply the corrected policy consistently at the applicable trust boundaries, including:

- Harness admission and run binding.
- Build attachment.
- Strict preflight.
- Installation qualification.
- Before-test checkpoint.
- Result discovery.
- Result ingestion.
- Plain report.
- Diagnostic export.
- Final-set publication.
- Published-set revalidation.
- Interruption recovery.

The applicable full and filesystem-only operations shall agree on the effective evidence state.

Do not permit different commands to derive contradictory qualification outcomes from the same immutable evidence history.

### 10.3 Multiple copy records

Evaluate each recorded copy independently under its original admission identity.

Do not use a run-wide count or a global boolean as a substitute for per-copy classification.

A run containing one eligible retirement and one confirmed invalidation remains blocked.

A run containing multiple eligible retirements may continue when every other qualification requirement is satisfied.

Preserve existing global and destination-specific blocking semantics for genuine adverse conditions.

## 11. Checkpoint inventory and result attribution

### 11.1 Historical inventory preservation

Retain the original physical inventory and the corresponding immutable checkpoint evidence.

A retirement shall not rewrite an earlier inventory to pretend that the historical copy never existed.

Preserve both:

- The physical inventory recorded at the applicable checkpoint.
- The later verified transition establishing the eligible copy's absence.

### 11.2 Future checkpoint admission

An independently retired historical copy shall not prevent an otherwise valid future checkpoint.

The harness shall continue treating its historical location as reserved.

Before issuing a new checkpoint, establish that:

- No permanent integrity violation exists.
- Required evidence is currently available.
- Every applicable retirement remains valid.
- No retired location has been reused.
- No existing outstanding action conflicts with the proposed action.
- The intended destination satisfies its existing build or test requirements.

The retirement itself shall never create or consume a checkpoint.

### 11.3 Outstanding test inventory comparison

The current implementation compares the before-test inventory against the current result inventory to determine whether earlier artifacts remain stable and whether a unique new action exists.

Inspect the existing logic corresponding to:

```swift
let added = Set(inventoryNow.keys).subtracting(before.keys)

let stable = before.allSatisfy {
    inventoryNow[$0.key] == $0.value
}
```

A qualified, durably recorded retirement may explain the absence of one exact, previously inventoried historical copy.

Allow this narrow difference only when the before-test entry matches the immutable admitted copy version and the complete retirement prerequisites remain satisfied.

Preserve strict comparison of all other entries.

The exception shall never:

- Treat a different missing result as the retired copy.
- Suppress an unrelated changed result.
- Remove a genuine new action from the added-result set.
- Treat an arbitrary disappeared artifact as stable.
- Discard competing results.
- Authorize an ambiguous checkpoint association.

A new action can be attributed only through the existing independent action verification requirements.

### 11.4 Result ingestion

Preserve the applicable semantics of:

```text
read-xcresult
--xcresult
--no-bundle
--reconcile-window-test
--tests-only
```

A retired historical copy shall not:

- Count as an unread destination result.
- Create a new destination smoke record.
- Establish an independent pass.
- Establish a failure solely through its qualified absence.
- Consume the destination's pending test checkpoint.
- Supply an incident resolution time.
- Supply evidence that no destination result was generated.
- Provide an alternative target for explicit ingestion.

Only the existing independently satisfied conditions may authorize absence reporting, reconciliation or retry.

A real new result accompanying a valid retirement shall retain all normal attribution, timing, uniqueness and failure-precedence checks.

### 11.5 Later discoveries

Preserve the existing handling of later result discoveries, changed evidence and successors.

A newly arrived duplicate shall not inherit the retirement of a different copy.

A new artifact at a different location remains subject to the applicable existing discovery and attribution rules.

Do not automatically ignore a newly arrived result solely because its content matches a previously retired copy.

## 12. Installation qualification and owner-facing behavior

### 12.1 Preflight and installation issuance

Preserve the distinction between:

- Application preflight readiness.
- Installation issuance.
- Historical result integrity.
- Installation qualification.
- Smoke verification.
- Final owner verification.

When a historical copy satisfies the retirement requirements and all other conditions hold, its absence shall not independently prevent:

- Release of the existing eligible installation token.
- Issuance of an authorized test checkpoint.
- Mobile installation comparison.
- E-2 qualification.
- Smoke evidence qualification.
- Subsequent authorized owner verification work.

Do not issue a replacement installation token merely because a redundant historical copy was retired.

Preserve existing installation sequence and replacement rules.

### 12.2 Owner-facing diagnostics

Improve the existing generic historical result integrity diagnostics.

Distinguish, where independently established:

- Verified historical copy remains present.
- Historical copy safely retired.
- Historical copy retirement pending original verification.
- Authoritative original missing.
- Original evidence changed.
- Historical copy changed.
- Historical copy replaced.
- Historical copy partially deleted.
- Historical copy location unsafe.
- Retired location reused.
- Required evidence temporarily unavailable.
- Source attribution conflict.
- Existing permanent integrity violation.

An illustrative successful diagnostic is:

```text
Historical result copy from ipad is no longer present.
Original result and attribution verified.
Copy retired. No additional action or credit recorded.
```

An illustrative successful preflight continuation is:

```text
ready. Installation 1 · self-check required
Installation token <current-token>
```

The precise wording may follow the existing CLI conventions.

The harness shall clearly communicate whether the owner may continue, whether a checkpoint has been issued and whether further recovery is possible.

When a genuine permanent violation exists, provide a specific redacted reason and the applicable diagnostic recovery procedure.

Do not expose private filesystem paths, raw action identities or protected owner evidence through additional diagnostics.

### 12.3 No discretionary override

Do not introduce an owner-facing bypass such as:

```text
--ignore-missing-copies
--accept-missing-results
--force-checkpoint
--clear-integrity
--reset-copy
```

The harness must establish eligibility automatically through the recorded and independently verified evidence.

Owner confirmation alone cannot establish a safe disappearance.

## 13. Publication consistency and redaction

### 13.1 Evidence-generation changes

A newly established retirement constitutes a change to the evidence inventory and effective evidence history.

Apply the existing Section 12.7 publication consistency requirements.

A retirement occurring after publication shall supersede any previously published set that depended on the earlier evidence generation.

This remains true even when the retirement is non-blocking for subsequent verification.

An eligible retirement permits a fresh publication after all applicable checks are satisfied.

It shall not preserve the validity of a publication captured against an earlier inventory.

### 13.2 Publication races

If an evidence change occurs during final-set creation, retain the existing protection against inconsistent publication.

Do not publish a set whose member files reflect different retirement or integrity states.

Revalidate the applicable evidence generation during capture and before completing publication.

Preserve:

- Exclusive destination creation.
- Existing collision controls.
- Independent member validation.
- Atomic publication behavior.
- Current-set verification.
- Prior publication invalidation.
- Required four-file consistency.

Repeated unchanged retirement observations shall not continuously invalidate otherwise current publications.

### 13.3 Redacted reporting

Update the applicable private and redacted reporting representations to distinguish:

- Total admitted historical copies.
- Currently present verified copies.
- Retired copies.
- Unavailable copies.
- Invalid copies.
- Applicable safe source destination categories.
- Redacted integrity reasons.

Use the minimum information necessary for review.

Preserve all existing redaction requirements.

Do not expose:

- Absolute local paths.
- Raw protected action identities.
- Raw filesystem identities.
- Private result contents.
- Protected installation tokens.
- Owner credentials.
- Device identifiers.
- Unnecessary file or bundle hashes.

Preserve the ability to generate diagnostic information when an integrity condition blocks final publication.

A diagnostic shall never independently grant owner verification credit.

## 14. Mandatory regression coverage

Implement executable regression verification for the following scenarios.

### 14.1 Admission and basic retirement

| ID | Scenario | Expected outcome |
|---|---|---|
| AM5-01 | No historical copies | Preserve normal behavior |
| AM5-02 | Original and admitted copy unchanged | Preserve verified state |
| AM5-03 | Exact Try 8 disappearance after accepted Mac build and before test checkpoint | Retire copy and permit applicable continuation |
| AM5-04 | Eligible disappearance with no other surviving redundant copy | Permit retirement |
| AM5-05 | Eligible disappearance with another surviving copy of the same original | Permit retirement |
| AM5-06 | One eligible disappearance and another unchanged copy from a different original | Preserve independent classifications |
| AM5-07 | Multiple independently eligible disappearances | Retire each independently |
| AM5-08 | Copy disappears during initial admission | Refuse admission |
| AM5-09 | Unverified historical copy disappears | Do not manufacture retirement |
| AM5-10 | Missing or ambiguous original admission reference | Reject retirement |

### 14.2 Authoritative original integrity

| ID | Scenario | Expected outcome |
|---|---|---|
| AM5-11 | Original disappears while copy remains | Permanently block |
| AM5-12 | Original and copy both disappear | Permanently block |
| AM5-13 | Original disappears following retirement | Permanently block |
| AM5-14 | Original replaced with byte-identical content | Detect replacement |
| AM5-15 | Original content modified | Permanently block |
| AM5-16 | Original temporarily unreadable | Withhold qualification |
| AM5-17 | Temporary source access restored with unchanged evidence | Permit applicable valid revalidation |
| AM5-18 | Original action identity conflict | Reject retirement |
| AM5-19 | Original checkpoint or attribution conflict | Reject retirement |
| AM5-20 | Original runtime or expansion evidence becomes contradictory | Preserve rejection |
| AM5-21 | Original has an unresolved or adverse evidence history | Reject retirement |
| AM5-22 | Original missing but another redundant copy survives | Preserve original evidence failure |

### 14.3 Filesystem safety

| ID | Scenario | Expected outcome |
|---|---|---|
| AM5-23 | Entire eligible copy directory absent with trusted parent intact | Permit retirement after full validation |
| AM5-24 | Empty copy directory remains | Reject as changed evidence |
| AM5-25 | Missing internal file | Reject as changed evidence |
| AM5-26 | Missing internal database or attachment | Reject as changed evidence |
| AM5-27 | Copy replaced with identical content under a new filesystem identity | Permanently block |
| AM5-28 | Copy replaced by a regular file | Permanently block |
| AM5-29 | Copy replaced by a symlink | Permanently block |
| AM5-30 | Parent directory disappears | Reject retirement |
| AM5-31 | Parent directory replaced | Reject retirement |
| AM5-32 | Redirected ancestor or unsafe path | Reject retirement |
| AM5-33 | Permission or temporary read failure | Withhold qualification |
| AM5-34 | Failed directory enumeration | Do not infer absence |
| AM5-35 | Copy changes during inspection | Fail closed |
| AM5-36 | Original changes during retirement inspection | Fail closed |
| AM5-37 | Candidate reappears during inspection | Fail closed |
| AM5-38 | Generic changed-result error without sufficient evidence | Do not authorize retirement |

### 14.4 Lifecycle and persistence

| ID | Scenario | Expected outcome |
|---|---|---|
| AM5-39 | Process restart after successful retirement | Preserve retirement |
| AM5-40 | Repeated audits of unchanged retirement | Idempotent state without journal growth |
| AM5-41 | Interrupted retirement operation | No unsupported credit or checkpoint |
| AM5-42 | Filesystem-only audit precedes full audit | Permit subsequent valid adjudication |
| AM5-43 | Filesystem-only audit without sufficient original evidence | No premature retirement |
| AM5-44 | Full audit followed by filesystem-only audit | Preserve valid state |
| AM5-45 | Retired copy reappears with identical bytes | Permanently block |
| AM5-46 | Retired location receives a different result | Permanently block and preserve new evidence |
| AM5-47 | Retired location receives another object type | Permanently block |
| AM5-48 | Earlier permanent invalidation followed by complete disappearance | Preserve invalidation |
| AM5-49 | Earlier changed copy followed by restoration and disappearance | Preserve adverse history |
| AM5-50 | One retirement and another independently invalid copy | Preserve global integrity block |
| AM5-51 | Legacy permanent invalid event with generic reason | No retroactive reinterpretation |
| AM5-52 | Temporary outage following retirement | Preserve retirement history and require revalidation |

### 14.5 Checkpoints and result attribution

| ID | Scenario | Expected outcome |
|---|---|---|
| AM5-53 | Valid retirement before initial test checkpoint | Permit checkpoint if otherwise eligible |
| AM5-54 | Retirement alongside a genuine uniquely attributable new result | Attribute only the genuine result |
| AM5-55 | Verified disappearance of an exact before-test copy with an unambiguous action delta | Preserve chronological and ownership requirements |
| AM5-56 | Disappearance prevents reliable outstanding-action association | Preserve ambiguity |
| AM5-57 | Retirement without any new test output | Do not consume pending checkpoint |
| AM5-58 | Explicit ingestion targets a retired path | Reject without consuming checkpoint |
| AM5-59 | Missing genuine test result | Preserve existing absence handling |
| AM5-60 | Truncated genuine test result | Preserve existing reconciliation requirements |
| AM5-61 | Genuine crash alongside an eligible retirement | Preserve failure |
| AM5-62 | Genuine test failure alongside an eligible retirement | Preserve failure |
| AM5-63 | Genuine result with an incorrect build identity | Preserve mismatch |
| AM5-64 | Multiple genuine new result bundles | Preserve existing ambiguity protections |
| AM5-65 | Unrelated new historical copy appears following retirement | No automatic exemption |

### 14.6 Qualification, publication and regression preservation

| ID | Scenario | Expected outcome |
|---|---|---|
| AM5-66 | Qualified retirement with otherwise eligible installation | Preserve current token eligibility |
| AM5-67 | Retirement with an unchanged existing installation issuance | No replacement issuance |
| AM5-68 | Eligible retirement with valid E-2 and independent smoke evidence | Permit applicable qualification |
| AM5-69 | Retirement after a current publication | Supersede stale set |
| AM5-70 | Retirement during publication | Reject inconsistent publication |
| AM5-71 | Fresh publication after stable retirement | Permit when all requirements hold |
| AM5-72 | Repeated unchanged audits following fresh publication | Preserve current-set validity |
| AM5-73 | Genuine integrity violation requiring diagnostic export | Preserve diagnostic availability |
| AM5-74 | Redaction and privacy canaries | No protected evidence disclosure |
| AM5-75 | Existing Amendment 1 regression coverage | Preserve outcomes |
| AM5-76 | Existing Amendment 2 regression coverage | Preserve outcomes |
| AM5-77 | Existing Amendment 3 regression coverage | Preserve all unaffected outcomes |
| AM5-78 | Existing Amendment 4 regression coverage | Preserve outcomes |
| AM5-79 | Existing CLI execution and recovery paths | Preserve behavior |
| AM5-80 | Complete synthetic three-device Try 8 reproduction through qualification and publication | No false integrity block or duplicate credit |

### 14.7 Existing Amendment 3 regressions

Retain all applicable Amendment 3 regression scenarios.

In particular, preserve:

- AM3-29, modification of an admitted copy.
- AM3-30, disappearance of the authoritative original.
- AM3-31, replacement with byte-identical contents.
- AM3-32, preservation of adverse history following restoration.
- AM3-33, later arrivals.
- AM3-34, idempotent scanning.
- AM3-36, continued integrity monitoring outside narrower discovery roots.
- AM3-44, genuine missing or truncated target evidence.
- AM3-46, publication invalidation.
- AM3-47, diagnostic availability.

AM3-30 explicitly concerns the authoritative original and remains unchanged.

Where an existing implementation fixture or incidental assertion expects permanent invalidation solely for qualified disappearance of an admitted redundant copy, revise that expectation explicitly under Amendment 5.

Identify every such changed expectation in the final report.

Do not broadly rewrite existing tests to make the new implementation pass.

### 14.8 Required Try 8 reproduction

Construct a controlled synthetic execution representing the observed Try 8 sequence.

The reproduction shall include:

1. An accepted iPad build.
2. Successful iPad preflight.
3. A correctly attributed passing iPad smoke result.
4. Successful synthetic iPad installation comparison and E-2 qualification.
5. iPhone destination preparation containing a verified copy of the iPad result.
6. An accepted iPhone build.
7. Successful iPhone preflight.
8. A correctly attributed passing iPhone smoke result.
9. Successful synthetic iPhone installation comparison and E-2 qualification.
10. Mac destination preparation containing two verified copies, originating from the iPad and iPhone respectively.
11. Successful Mac checkpoint admission.
12. Successful Mac build attachment.
13. Controlled disappearance of the Mac's redundant iPad result copy within the synthetic fixture.
14. Preservation of both authoritative original bundles.
15. Preservation of the remaining verified copies.
16. The original implementation's permanent invalidation.
17. The corrected implementation's safe retirement decision.
18. Successful Mac preflight and eligible installation-token release.
19. Successful Mac before-test checkpoint.
20. Independent Mac test execution representation.
21. Successful ingestion of the genuine Mac result.
22. Correct independent three-device qualification.
23. Applicable successful synthetic publication validation.
24. Detection of a subsequent reappearance or authoritative evidence discrepancy.

The disappearance shall be simulated only within the controlled temporary fixture.

No actual owner execution files shall be accessed, removed or modified.

### 14.9 Regression implementation requirements

Exercise the actual production implementation of:

- Result inventory.
- Copy admission.
- Original attribution.
- Full and filesystem-only audits.
- Integrity state evaluation.
- Immutable journal persistence.
- Checkpoint issuance.
- Result discovery and ingestion.
- Installation qualification.
- Reporting.
- Redaction.
- Publication and revalidation.

A separate duplicate implementation of the proposed algorithm is insufficient.

Include negative controls demonstrating that the regression verification detects:

- Treating every missing path as an eligible retirement.
- Treating every generic inventory change as a disappearance.
- Ignoring original evidence loss.
- Accepting a partially deleted bundle.
- Accepting a replaced parent directory.
- Clearing an earlier integrity violation.
- Reusing a retired location.
- Suppressing a genuine failed action.
- Weakening checkpoint attribution.
- Preserving an obsolete publication after retirement.

Use the established temporary verification infrastructure in a fresh authorized workspace under `.tmp/r2/`.

Preserve the existing separation between production evidence handling and synthetic test inputs.

Do not introduce an unauthorized permanent test framework or an additional owner-facing test inventory.

Clearly distinguish executed production-path tests, synthetic Apple tool responses, synthetic filesystem behavior, real filesystem operations in controlled temporary storage and physical Apple-platform verification.

Synthetic evidence shall never grant owner verification credit.

## 15. Existing owner execution and evidence preservation

Attempt 3, Try 8 remains historical owner execution evidence.

The successfully recorded iPad and iPhone smoke actions and imported E-2 results remain meaningful observations.

The observed successful physical iPad smoke execution provides evidence that the Amendment 4 correction operated successfully for the tested iPad presentation.

The Mac application's accepted build and strict preflight readiness remain distinct from the subsequent historical-result integrity failure.

Do not classify the refused Mac before-test checkpoint as:

- A Mac compilation failure.
- A failed Mac smoke execution.
- A failed navigation assertion.
- A failed application identity assertion.
- A failed application installation.

The Mac test checkpoint was not issued.

Preserve all historical records and their original statuses.

Do not:

- Restore the missing copy.
- Reconstruct the missing copy.
- Modify an existing copy-integrity event.
- Clear the permanent integrity violation.
- Manufacture a historical retirement.
- Delete or replace a historical result.
- Issue another historical checkpoint.
- Attempt retroactive qualification.
- Transfer historical owner evidence into a corrected run.

Where the original trusted execution environment remains available, the owner may preserve diagnostics through the existing procedure.

```sh
swift run lisa-verify report "$RUN"
```

Then, using a fresh unused diagnostic filename:

```sh
swift run lisa-verify export "$RUN" --redacted "$TRY/diagnostic-01.json"
```

Do not instruct the owner to execute or ingest a Mac test action for a checkpoint that was never issued.

A diagnostic does not support sign-off.

## 16. Future owner verification

Following the correction, the owner shall execute a fresh verification try associated with the corrected source revision.

Remain within Attempt 3 unless the governing owner verification procedure independently requires otherwise.

Use the next unused try number, expected to be Try 9 if it remains unused.

All required destination evidence shall be generated within the same corrected run.

The corrected Xcode-window workflow shall support the observed historical copy disappearance scenario when every applicable retirement prerequisite is satisfied.

Preserve the existing CLI workflow as an independent supported execution option.

The owner shall not be required to manually preserve redundant historical copies inside Xcode-managed DerivedData directories beyond the ordinary evidence-preservation instructions.

The owner shall continue preserving authoritative evidence and refrain from manually deleting, moving, replacing or modifying result artifacts.

The owner shall not be instructed to deliberately reproduce a disappearance through manual deletion during real verification.

A naturally observed eligible disappearance shall be handled through the corrected automatic integrity policy.

If no historical copy disappears during the next physical verification, record that the specific physical retirement behavior remains unobserved. Do not require a destructive manual reproduction.

The absence of a naturally occurring copy disappearance shall not independently prevent ordinary X1 qualification.

## 17. Documentation requirements

Review and update the applicable documentation and governed development records, including:

- `Harness/docs/SETUP-APPLE.md`
- `Harness/docs/RESULTS.md`
- `Harness/README.md`, where applicable.
- `docs/DECISIONS.md`
- `docs/VERIFICATION-SCENARIOS.md`
- `R2-CHECKPOINT.md`

Record the specification correction under D-78.

Preserve the distinction between:

- Authoritative original result evidence.
- A verified, currently present historical copy.
- A retired historical copy.
- An unavailable evidence condition.
- A permanently invalid evidence condition.

Document:

- The observed Try 8 failure.
- The successful physical iPad verification under Amendment 4.
- The corrected interpretation of Amendment 3, Section 7.2.
- Applicable retirement prerequisites.
- Conditions permitting the owner to continue.
- Conditions requiring the owner to stop.
- Installation-token release behavior.
- Checkpoint issuance behavior.
- Genuine failure and mismatch handling.
- Publication invalidation following an evidence-generation change.
- Supported diagnostic recovery.
- The supported CLI alternative.
- Remaining Apple-platform observations associated with externally managed DerivedData.

Do not silently rewrite prior decisions or historical execution records.

Preserve the parent plan and all preceding amendment files as historical governing documents.

Follow the existing checkpoint and verification-record conventions.

## 18. Scope exclusions

This amendment does not authorize:

- General Lisa feature development.
- Resumption of paused M3 development.
- Changes to unrelated R1 or R2 functionality.
- Changes to proof application navigation.
- Changes to runtime identity extraction.
- Relaxation of authoritative original evidence requirements.
- Relaxation of initial duplicate admission.
- Relaxation of build ownership.
- Relaxation of genuine test attribution.
- Relaxation of failure precedence.
- Automatic approval of missing artifacts.
- Manual evidence integrity overrides.
- Modification of historical owner evidence.
- Automatic X1 acceptance.
- Changes to the pending Design A policy decisions.
- Access to personal credentials.
- Live account or external service access.
- Unapproved physical-device execution.
- GitHub writes, pushes, pull requests or remote repository modification.

Any genuinely necessary change outside this scope shall be separately identified for owner review.

## 19. Completion criteria

The amendment implementation may be reported complete only when:

1. The amendment has been stored and separately recorded.
2. The existing implementation and previous specification have been independently evaluated.
3. The Try 8 failure has been reproduced through a controlled fixture.
4. Eligible redundant copy disappearance is safely distinguished from original evidence loss.
5. Complete disappearance is distinguished from partial deletion, replacement, modification and unsafe filesystem behavior.
6. Independent original attribution is revalidated before retirement.
7. Historical admission records remain immutable.
8. Retirement persists across restarts.
9. Retired locations remain monitored against reappearance.
10. Existing permanent integrity violations remain permanent.
11. The corrected policy is consistently applied across full and filesystem-only audits.
12. Applicable checkpoint and installation-token behavior is preserved.
13. Genuine result discovery and adverse evidence remain independently protected.
14. Publication consistency and redaction remain intact.
15. Applicable mandatory regression scenarios have been executed and accurately reported.
16. Amendments 1, 2 and 4 and the unaffected requirements of Amendment 3 retain their existing behavior.
17. Documentation and governed development records have been updated.
18. Historical owner evidence has remained untouched.
19. Outstanding physical-platform verification has been explicitly identified.

Implementation completion and owner verification completion remain separate statuses.

Successful development-side regression verification shall not grant X1 owner verification credit.
