# Contoso-Diamond-CMR-Deployments
This is a repo that can help deployments using copilot managed runtime. This is early stages

## What is implemented

This public demonstration builds the latest **committed GitHub demo source**
selected when you manually dispatch a workflow. It records the exact Git SHA,
deploys that build to a configured Test app, and optionally promotes the same
payload to a separate Prod app after a protected-environment approval.

**It is not wired to the source of any existing Copilot Studio/Cowork app.**
Those apps may have platform-managed Git repositories. A Studio save does not
update this repository. A source-access/synchronization adapter must be validated
before this can release their latest changes.

The intended platform service uses a **central app/target registry and automated
one-time provisioning**, not per-app GitHub variables. That extension is not yet
implemented. See [the onboarding design and source-access acceptance gate](docs/SETUP.md#11-extend-to-real-maker-created-apps-later).

No real app/environment identifiers, credentials, SharePoint destinations or
existing application artifacts are committed here.

```mermaid
flowchart LR
    EDIT["Edit demo on protected default branch"] --> RUN["Manual dispatch: capture full Git SHA"]
    RUN --> BUILD["Build and test once; no deployment secrets"]
    BUILD --> PACK["Pack compiled files for Test"]
    PACK --> TEST["Deploy and verify Test"]
    TEST --> REVIEW["Human validates app; Prod environment approval"]
    REVIEW --> PROMOTE["Reuse tested bytes; change app identity only"]
    PROMOTE --> PROD["Deploy and verify Prod; no rebuild"]
```

| Workflow | Purpose | Needs credentials? |
| --- | --- | --- |
| `Validate demo` | Build and guard tests on push/PR | No |
| `Verify deployment identity (read only)` | Verify service-principal access to the configured target | Yes; never deploys |
| `Release latest demo source` | Build current dispatch commit, Test deployment, optional Prod promotion | Yes; disabled until configured |

The official Microsoft `install-ms-cli`, `ms-app-pack` and `ms-app-deploy` actions
are pinned to an immutable revision. CLI **1.0.1** is pinned and was locally
validated for offline packing of this static demo. **Live service-principal
authentication/deployment has not yet been verified.**

## Start here

Follow [the step-by-step setup guide](docs/SETUP.md). Use dedicated demo app targets:
enabling deployment uploads this demo's content and can replace the current app.
Do not point it at an important existing app merely to test permissions.

The repository owner must configure `test` and `prod` GitHub environments:

| Environment setting | Kind | Purpose |
| --- | --- | --- |
| `CMR_APP_ID` | Variable | Runtime destination app ID |
| `CMR_ENVIRONMENT_ID` | Variable | Runtime destination environment ID |
| `CMR_DEPLOY_ENABLED` | Variable; initially `false` | Explicit stage enablement |
| `PP_SP_CLIENT_ID` | Secret | Entra application/client ID |
| `PP_SP_TENANT_ID` | Secret | Tenant ID |
| `PP_SP_CLIENT_SECRET` | Secret | Client secret **Value**, never committed |

For Prod, configure required reviewers and prevent self-review where supported.
**`environment: prod` does not itself create an approval gate.** Do not enable
production if an enforceable reviewer gate is unavailable.

## Tomorrow's release

After setup:

1. Edit `examples\hello-runtime\index.html`, commit/review/merge to the default branch.
2. Run **Release latest demo source** from that branch with `include_prod=false`.
3. The build uses that dispatch's full SHA, not a November 25 ZIP or an uncommitted edit.
4. Open Test and verify behavior.
5. To release both stages in one run, dispatch with `include_prod=true`; approve
   the waiting Prod job only after validating the Test app from that same run.

The current workflow does not separately promote an arbitrary earlier workflow
run. Including Prod launches a new build/Test run and promotes *that* run's build.
New commits made after dispatch do not change the in-flight release.

The pack step invokes a generated no-op build command because the actual app
build already ran in the credential-free build job. Prod never runs npm build
or `ms-app-pack`. Archive/client/non-configuration payload hashes bind promotion
to verified Test evidence.

## Local checks

Requires Node >=24.11.0 and PowerShell:

```powershell
npm ci --ignore-scripts --no-audit --no-fund
npm test
npm run build
.\tests\Test-Releases.ps1
```

Without `BUILD_SHA`, the local app displays `local-preview`; that is deliberately
rejected as production release provenance. The workflow sets a full commit SHA.

## Boundaries

- Only the connector-free static demo is supported by these envelope helpers.
- Source repository access and deployment authorization are separate.
- Artifact validation does not prove runtime usability. The Prod reviewer must
  validate Test; production smoke checks remain manual.
- A pending or ambiguous deployment fails independent commit verification and
  blocks Prod. Inspect the service before retrying; do not blindly re-run jobs.
- Concurrency serializes this workflow, not other repos, UI changes or local CLI.
- There is no global request ledger, automated ownership transfer, provisioning,
  rollback, or tenant-wide app inventory.
- Public repo artifacts/logs can expose code/configuration. Use only public-safe
  demo content here; move real internal releases to approved private storage.
- Changing pipeline code can change its controls. Protect the default branch,
  require reviews and scope credentials carefully.

See [Microsoft's Actions guide](https://learn.microsoft.com/microsoft-365/copilot-managed-runtime/developer/apps/deploy-managed-apps-github-actions)
for the underlying action contracts and environment authorization.
