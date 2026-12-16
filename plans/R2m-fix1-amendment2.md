# R2m-fix1-amendment2

## X1 runtime build identity accessibility and evidence extraction

| Property | Value |
|---|---|
| Project | Lisa |
| Parent plan | R2m-fix1, Revision 17 |
| Preceding amendment | R2m-fix1-amendment1 |
| Amendment number | 2 |
| Authorization | Owner-authorized |
| Scope | X1 owner verification harness |
| Origin | Attempt 3, Try 3, macOS owner verification |
| Classification | Harness implementation defect and accessibility contract clarification |
| General development | Paused |
| Owner verification | Pending successful execution after correction |

## 1. Purpose

Correct the X1 proof application smoke-test harness so that the runtime build identity can be reliably obtained through supported Apple accessibility interfaces and retained as independently verifiable evidence.

The correction shall preserve the full build attribution chain, existing evidence integrity requirements, platform coverage, and failure semantics.

This amendment neither grants owner verification credit nor authorizes subsequent Lisa development.

## 2. Relationship to the approved plan

The approved `R2m-fix1` Revision 17 remains authoritative except where this amendment explicitly modifies its requirements.

`R2m-fix1-amendment1` remains effective in full.

In particular, Amendment 1's treatment of repeated, byte-identical build identities in applicable Xcode build logs shall remain unchanged.

This amendment concerns the transfer of the runtime build identity from the launched proof application through XCTest into the result bundle.

Its affected requirements include the relevant portions of:

- D-78, particularly runtime build attribution and verification coverage.
- Step 17, proof application identity presentation.
- Step 24, proof application smoke tests.
- Steps 43–44, downstream evidence consumption and attribution, where applicable.
- The existing smoke-test preservation requirements in Section 5.

The restriction requiring preservation of existing smoke assertions remains effective. A narrow exception is authorized to replace the defective label-only identity predicate and its corresponding label-only attachment read with an equivalent or stronger platform-aware assertion and extraction mechanism.

Every other existing assertion and verification obligation remains effective.

This amendment does not modify Step 37 or supersede Amendment 1.

## 3. Observed failure

### 3.1 Owner execution context

The failure occurred during the macOS X1 owner verification smoke test.

| Property | Observed value |
|---|---|
| Attempt | 3 |
| Try | 3 |
| Device category | Mac |
| Case | `OV-APPLE-X1-01` |
| Application | `LisaProof` |
| Scheme | `X1-macOS` |
| UI test target | `LisaOwnerUITests-macOS` |
| Source revision | `3162064baca32e216185bfffdfdf244362301fb3` |

The observed execution had already established the following.

- The build attachment was accepted.
- The repeated build log occurrences resolved to one distinct build identity under Amendment 1.
- Strict Apple preflight returned ready.
- The embedded build action and source revision agreed with the accepted build.
- The accepted build and strict preflight agreed on the application fingerprint.
- The proof application launched.
- The test reached the Results interface.
- The test-plan expansion verification passed.

The smoke test subsequently reported:

```text
XCTAssertTrue failed - the build identity is missing
```

### 3.2 Defective implementation

The observed implementation in `Apps/OwnerVerification/Shared/ProofSmokeUITests.swift` contained the following logic.

```swift
let identity = app.staticTexts[ProofAccessibilityID.buildIdentityText]
let available = identity.waitForExistence(timeout: 5)
    && !identity.label.isEmpty
XCTAssertTrue(available, "the build identity is missing")
if available {
    keep("lisa-proof-app-build", identity.label)
}
```

The retained accessibility hierarchy contained a `StaticText` element with the expected `buildIdentityText` identifier.

The hierarchy exposed identity-related content through its value representation. The displayed value began with a prefix matching the accepted build action.

The existing implementation nevertheless required a nonempty `XCUIElement.label`.

Consequently, the runtime identity assertion failed and the required `lisa-proof-app-build` attachment was absent.

The observed hierarchy abbreviates the displayed value. It does not establish whether the complete underlying `XCUIElement.value` string was available to XCTest.

That distinction shall be preserved during diagnosis and implementation.

### 3.3 Defect classification

The confirmed defect is an invalid assumption that the required accessibility content will always be available through `XCUIElement.label`.

The approved verification requirement concerns the complete runtime identity produced by the launched application.

It does not require that every supported Apple platform expose that identity through one particular accessibility property.

The existing identifier alone does not establish that the required content can be retrieved through `.label`.

The failure is therefore classified as a harness implementation defect requiring clarification of the accessibility extraction contract.

The observed failure does not establish that the launched application had an incorrect embedded build identity.

It also does not establish that accepting an arbitrary accessibility value would be sufficient.

## 4. Normative runtime identity contract

### 4.1 Evidence origin

The smoke test shall obtain the runtime identity from the accessibility representation of the launched proof application's designated build identity element.

The existing stable identifier shall be preserved.

```swift
ProofAccessibilityID.buildIdentityText
```

The existing bounded wait for element availability shall be preserved or replaced with demonstrably equivalent bounded behavior.

The test shall establish that the intended element exists and can be identified unambiguously.

### 4.2 Required payload

The runtime identity shall contain the complete existing three-component representation.

```text
<build-action-UUID> <full-source-commit> <full-application-fingerprint>
```

The components shall retain the canonical representation emitted by the existing proof application and required by the verifier.

The current contract requires:

- One complete hyphenated build-action UUID.
- One complete 40-character hexadecimal source commit.
- One complete 64-character hexadecimal SHA-256 application fingerprint.
- Exactly one ASCII space between adjacent components.
- No leading or trailing whitespace.
- No additional content.

The implementation shall preserve the original emitted representation, including case.

The existing proof application identity producer and downstream comparison contract shall be inspected to confirm these requirements.

A prefix, abbreviated display, placeholder, partial component, or formatted summary shall never constitute sufficient runtime identity evidence.

### 4.3 Platform-aware extraction

The harness shall support legitimate differences in accessibility property exposure across macOS, iOS, and iPadOS.

At minimum, evaluate the string content available through the designated element's:

```swift
element.label
element.value as? String
```

A lossless bridged string representation may be supported where appropriate.

The implementation shall resolve one unambiguous, complete, valid identity from the same runtime element.

The following behavior is required.

| Available representation | Required behavior |
|---|---|
| Complete identity in label only | Accept |
| Complete identity in value only | Accept |
| Identical complete identity in both | Accept once |
| Empty label and complete value | Accept |
| Complete label and absent value | Accept |
| Neither property supplies a complete identity | Fail |
| Two different complete identities | Fail |
| Only abbreviated identity content | Fail |
| Only placeholder or unavailable content | Fail |
| Only unsupported non-string content | Fail |
| Multiple ambiguous matching elements | Fail |
| Missing designated element | Fail |

A recognized presentation-only companion string may coexist with a complete identity when it is demonstrably consistent with that identity.

For example, the existing visible caption containing the action, commit, and fingerprint prefixes may be recognized if its format and all represented prefixes agree with the complete payload.

Such a caption shall never independently establish the runtime identity.

Unexplained conflicting text, incompatible prefixes, malformed identity claims, and ambiguous complete candidates shall fail closed.

Do not implement a simplistic first-nonempty-property selection rule.

### 4.4 Prohibited evidence sources

The following shall never be used to construct, complete, substitute, repair, or select an otherwise ambiguous runtime identity:

- The expected build attachment.
- The accepted build receipt.
- The strict preflight result.
- The verifier's expected identity.
- Test-plan environment variables.
- The test runner's source revision.
- A separately opened application bundle or embedded identity plist.
- Build logs.
- Accessibility debug descriptions.
- Hierarchy text exports.
- Screenshots.
- Hardcoded identity values.
- Reconstructed or concatenated partial components.
- Stringification of arbitrary accessibility objects.

The runtime evidence shall remain independently obtained from the launched proof application.

### 4.5 Proof application accessibility exposure

Inspect the existing implementation in:

- `Apps/Proof/Results/ResultsView.swift`
- `Apps/Proof/Results/ProofBuildIdentity.swift`
- `Apps/Proof/App/ProofAccessibilityID.swift`

The existing proof application presents abbreviated identity components visually and supplies a complete identity through its accessibility representation.

Determine whether the existing accessibility producer reliably exposes the required complete payload to XCTest on the supported platforms.

If correcting the consumer alone is sufficient, preserve the existing producer.

If the producer cannot supply the complete runtime payload reliably, a narrowly scoped proof-application accessibility correction is authorized.

Any producer correction shall preserve:

- The application's existing runtime identity origin.
- Independent application fingerprint computation.
- The visible Results interface and existing abbreviated presentation.
- The stable accessibility identifier.
- The complete runtime identity contract.
- The separation between proof-only functionality and production functionality.

Do not introduce a test-only mechanism that feeds the expected identity back into the launched application.

## 5. XCTest assertion and attachment requirements

The corrected smoke test shall retain the existing functional assertions, launch behavior, navigation checks, context checks, and diagnostic attachment behavior.

The identity assertion shall distinguish meaningful failure conditions, including:

- Missing element.
- Ambiguous element.
- Present element without usable content.
- Incomplete or malformed identity.
- Conflicting accessibility representations.

Diagnostics shall remain appropriately redacted and shall not unnecessarily expose raw runtime identifiers or private execution information.

Upon successful extraction, the smoke test shall retain exactly one attachment named:

```text
lisa-proof-app-build
```

The attachment shall contain the complete, unmodified runtime identity string obtained from the selected accessibility representation.

The attachment shall retain `.keepAlways` before being added to the test result.

Existing diagnostic attachments and their failure-path behavior shall remain intact, including:

```text
lisa-proof-tabs
lisa-proof-hierarchy
lisa-proof-results
lisa-proof-screen
```

Preserve both existing smoke-test methods and their verification roles.

Do not create additional counted smoke-test methods that alter the expected X1 test inventory.

Do not solve the defect through unconditional success, skipped assertions, arbitrary sleeps, weakened timeouts, or suppression of XCTest failures.

## 6. Independent evidence verification

The existing downstream evidence comparison remains mandatory.

In particular, preserve the independent comparison implemented in `Harness/Sources/LisaVerifyKit/VerifyXcresultSummary.swift` and the related result ingestion and X1 attribution machinery.

The verifier shall continue requiring exact agreement between the extracted application attachment and the expected representation derived independently from:

```text
accepted build action
accepted source commit
accepted application fingerprint
```

Preserve all existing required attachments, including:

```text
lisa-proof-app-build
lisa-proof-commit
lisa-proof-expansion-target
```

The proof application's runtime evidence and test-plan expansion evidence shall remain independent.

A syntactically complete but incorrect runtime identity shall remain available to the downstream verifier for rejection as a mismatch.

The UI test shall never replace an incorrect but complete runtime identity with the expected identity.

Missing required attachments, mismatched identities, failed tests, and proven crashes shall retain their existing rejection semantics.

Preserve existing failure precedence, X1 attribution rules, and applicable negative verification scenarios, including S4, S6, and S13.

No manual fallback shall excuse an established failure or mismatch.

## 7. Mandatory regression coverage

The implementation shall include executable regression verification covering the following scenarios.

| ID | Scenario | Expected result |
|---|---|---|
| AM2-01 | Full identity available exclusively through label | Accept |
| AM2-02 | Empty label and full identity available through value | Accept |
| AM2-03 | Identical complete identities in both properties | Accept once |
| AM2-04 | Full identity with a matching recognized visual summary | Accept complete identity |
| AM2-05 | Full identity with a conflicting visual summary | Reject |
| AM2-06 | Neither property contains usable identity content | Reject |
| AM2-07 | Missing designated accessibility element | Reject |
| AM2-08 | Multiple ambiguous matching elements | Reject |
| AM2-09 | Distinct complete identities in label and value | Reject |
| AM2-10 | Abbreviated identity without a complete candidate | Reject |
| AM2-11 | Missing, truncated, or malformed UUID | Reject |
| AM2-12 | Missing, truncated, or malformed source commit | Reject |
| AM2-13 | Missing, truncated, or malformed fingerprint | Reject |
| AM2-14 | Placeholder or unavailable identity components | Reject |
| AM2-15 | Invalid separators, additional whitespace, or extra content | Reject |
| AM2-16 | Unsupported non-string value without a valid alternative | Reject |
| AM2-17 | Complete but incorrect build action | Reject downstream |
| AM2-18 | Complete but incorrect source commit | Reject downstream |
| AM2-19 | Complete but incorrect application fingerprint | Reject downstream |
| AM2-20 | Valid application attachment with incorrect test-plan expansion evidence | Reject downstream |
| AM2-21 | Passing smoke action with missing mandatory build attachment | Reject downstream |
| AM2-22 | Failed or crashed smoke action with otherwise valid attachments | Preserve failure |
| AM2-23 | Valid complete runtime identity | Retain exactly one unmodified `.keepAlways` attachment |
| AM2-24 | Existing Amendment 1 positive and negative scenarios | Preserve existing outcomes |

Reproduce the original label-only defect with a controlled fixture containing an empty label and a synthetically complete valid value.

Demonstrate that the original implementation rejects this fixture and the corrected implementation accepts it.

Explicitly distinguish that synthetic fixture from the abbreviated accessibility hierarchy retained during the actual owner execution.

Exercise the real production extraction logic wherever technically possible. A separate duplicate implementation tested in isolation is insufficient evidence that the corrected production path works.

Cover both property orderings for relevant conflicting and presentation-only combinations.

Verify that existing diagnostics, smoke-test inventory, attachment retention, evidence comparison, and privacy behavior remain intact.

Follow the approved plan's existing testing boundaries and temporary test infrastructure requirements. Use an isolated fresh temporary verification directory under the applicable `.tmp/r2/` structure.

Do not introduce an unauthorized permanent test harness or expand the owner-facing test inventory.

Document platform-dependent verification that cannot be executed in the available development environment.

Synthetic verification shall never be represented as physical-device verification.

## 8. Existing owner execution and evidence preservation

Attempt 3, Try 3 is an observed failed macOS XCTest execution.

Preserve its existing records and evidence.

At the time of diagnosis, the Mac build was accepted, strict preflight was ready, the test checkpoint remained open, and successful smoke-result ingestion had not been established.

Do not infer a completed ingestion event from the existence of an `.xcresult` bundle.

Do not:

- Rewrite the failed result.
- Manufacture a missing attachment.
- Modify the historical build or preflight receipt.
- Delete or replace the existing ledger.
- Reopen or reset consumed checkpoints.
- Repair a historical application bundle.
- Reclassify a failed execution as successful.
- Reuse historical evidence to establish credit for modified source.

If the original trusted execution worktree remains available and valid, the owner may complete the existing failure-recording procedure prescribed by `Harness/docs/SETUP-APPLE.md`.

If it is unavailable, preserve the remaining evidence and use only the established trusted-checkout diagnostic and recovery procedures. Recreating a worktree shall not establish historical verification credit.

The owner shall execute the corrected implementation through a fresh verification try associated with the corrected source revision.

Remain within Attempt 3 unless the governing owner verification procedure independently requires otherwise.

Use the next unused try number.

All required build, preflight, smoke, and submission evidence shall be generated through the applicable authorized workflow.

No historical result is retroactively credited by this amendment.

## 9. Documentation requirements

Review the relevant current documentation, including:

- `Harness/docs/SETUP-APPLE.md`
- `Harness/docs/RESULTS.md`
- Applicable X1 verification instructions.
- Applicable checkpoint and decision records.

Update only the portions necessary to describe the corrected accessibility contract, identity diagnostics, evidence requirements, and owner recovery procedure.

Clearly distinguish:

- Successful application build.
- Successful build attachment.
- Successful strict preflight.
- Successful runtime identity extraction.
- Successful smoke-result ingestion.
- Successful owner verification.

Document the appropriate response to a missing, incomplete, or conflicting runtime identity.

Avoid instructions that encourage manual attachment construction, evidence substitution, repeated execution against an invalid checkpoint, or reuse of stale build evidence.

Preserve the original approved plan and Amendment 1 as historical governing documents.

Record implementation and verification progress through the existing append-only or otherwise governed checkpoint procedure.

## 10. Scope exclusions

This amendment does not authorize:

- General Lisa feature development.
- Advancement into subsequent R2m milestones or M3.
- Changes to unrelated R1 or R2 production behavior.
- Changes to unrelated accessibility interfaces.
- Weakening build provenance or fingerprint requirements.
- Changes to accepted build identity uniqueness rules.
- Changes to owner acceptance criteria.
- Relaxation of device coverage.
- Modification of historical owner evidence.
- Automatic owner verification credit.
- Unapproved real-device execution.
- Access to personal credentials, real service data, or live accounts.
- GitHub writes, pushes, pull requests, branch publication, or remote repository modifications.

Any genuinely necessary correction outside this scope shall be separately identified for owner review.

## 11. Completion criteria

The amendment's implementation may be reported complete only when:

1. The amendment has been stored and recorded in the required location.
2. The observed implementation defect has been independently evaluated.
3. The runtime accessibility extraction contract has been implemented.
4. The existing full runtime identity and exact downstream verification requirements remain intact.
5. The required regression scenarios have been exercised to the extent supported by the authorized environment.
6. All applicable existing regression checks have been completed without introducing new failures.
7. The existing smoke-test assertions, inventory, and diagnostic behavior have been preserved.
8. Relevant owner-facing documentation and development checkpoints have been updated.
9. Historical owner execution evidence has remained untouched.
10. Remaining platform-dependent and owner-dependent verification has been explicitly identified.

Implementation completion and owner verification completion remain separate statuses.

Successful development-side regression verification does not grant X1 owner verification credit.
