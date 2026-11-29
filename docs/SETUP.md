# Manual setup: GitHub source to Managed Runtime Test and Prod

This is the repeatable setup for the public demo, not an instruction to upload
your existing internal apps. The workflows contain no tenant-specific IDs or
credentials and cannot deploy until you configure them.

## 1. Understand the identities

| Identity | Role |
| --- | --- |
| GitHub user/collaborator | Edits/pushes pipeline files; does not authorize Managed Runtime |
| Entra app registration | Defines the deployment application/client ID |
| Entra service principal | Tenant-local deployment identity under Enterprise applications |
| Runtime app ID | Destination app selected by `ms.config.json` |
| Environment ID | Destination Power Platform environment |

Microsoft supplies reusable Actions. This repository supplies your source,
workflow and configuration. You supply the Entra identity and environment grants.

## 2. Prepare dedicated runtime targets once

Choose approved, distinct Test and Prod environments with effective external
artifact deployment enabled. Ask the appropriate admin to confirm environment
group policies. Empty `ms app list` output is not policy or permission evidence.

Use the CLI's documented `ms app create --repo none` flow to create dedicated
demo apps, one in each environment. For example, with your own environment IDs:

```powershell
ms app create .\demo-targets\test `
  --display-name "Managed Runtime Public Demo - Test" `
  --environment-id "<YOUR_TEST_ENVIRONMENT_ID>" --repo none --cloud public `
  --build-path dist --build-command "npm run build" --build-entry-point index.html

ms app create .\demo-targets\prod `
  --display-name "Managed Runtime Public Demo - Prod" `
  --environment-id "<YOUR_PROD_ENVIRONMENT_ID>" --repo none --cloud public `
  --build-path dist --build-command "npm run build" --build-entry-point index.html
```

Use a separately approved local scratch path, not this repository's source folder.
Read the generated config and record exact app/environment IDs. No need to commit
the generated scaffold here. An app can be created before local scaffolding fails;
if a command is ambiguous, inspect cloud state before retrying to avoid duplicates.

Targets are long-lived: ordinary releases update their existing IDs/URLs.
Do not create new apps on every pipeline run. Grant app Play/Edit permissions
separately using supported sharing controls; deployment does not establish them.

## 3. Register the deployment identity in Microsoft Entra ID

In the tenant containing the target environments:

1. Azure portal > Microsoft Entra ID > App registrations > New registration.
2. Use a single-tenant registration, such as `cmr-demo-test-deployer`.
3. Leave redirect URI empty.
4. Record Application (client) ID and Directory (tenant) ID.
5. Locate the corresponding Enterprise application and record its Object ID.
6. Create an approved-duration client secret under Certificates & secrets.
7. Copy the secret **Value** directly into protected GitHub environment secrets.

Never paste a secret in chat, Markdown, a workflow file, source or command history.
The secret's **ID** is not the credential. Plan rotation/expiry monitoring.
Separate Test and Prod registrations limit the blast radius; one identity with
both grants should only be used if explicitly approved for the demo.

## 4. What permissions does the app registration need?

**Do not add arbitrary Microsoft Graph delegated/application API permissions
to make deployment work.** The documented deployment authorization is an
environment grant to the service principal.

First determine whether each target environment is Dataverse-enabled.

### Dataverse-enabled

Power Platform admin center > environment > Settings > Users + permissions >
Application users:

1. Create an application user for the registration's client ID.
2. Select the business unit.
3. The current Microsoft deployment guide specifies **System Administrator**
   and **System Customizer** roles.
4. Verify the application user and intended environment.

#### Is System Administrator really required? What is it for?

**For Microsoft's currently documented deployment recipe, yes. We have not
established that it is the smallest possible permission set.** The deployment
guide explicitly requires both roles and associates missing roles with:

```text
Forbidden - 'Repositories.MicrosoftApps.Deploy.Write'
```

This is environment authorization for the unattended deployment identity.
It is not a solution-import requirement, does not turn the app into
solution-based ALM, and does not mean the app itself needs Dataverse data.
The app registration authenticates the identity; the application user's
environment roles authorize its operations.

| Question | Answer |
| --- | --- |
| Does this make the identity tenant Global Administrator? | No. This Dataverse role is scoped to the particular environment. |
| Is it limited to deploying this one app? | No. System Administrator is a broad environment role with full Dataverse administration and data access. Treat the credential accordingly. |
| Why assign System Customizer as well? | Microsoft's deployment recipe names both. Its internal role checks and minimum privilege set are not explained; do not assume one can be omitted. |
| Can a custom deployment-only role replace them? | Not established by this demo or the cited deployment guide. Obtain supported privilege guidance and validate it in isolation before relying on it. |
| Does a successful read-only canary prove deployment permission? | No. It proves the checked read operation; an approved Test deployment is still needed to establish write access. |
| Should every maker or maker environment receive this grant? | No. Onboard approved target environments and deployment identities deliberately. |

For the demo, use dedicated Test/Prod targets in approved environments and keep
deployment disabled until the grants are approved. Dedicated app targets avoid
overwriting important apps, but **do not narrow an environment-wide role**.
Dedicated environments limit that role's scope more effectively.

For production, prefer separate Test/Prod service principals and environment
secrets, enforce the Prod reviewer gate, protect pipeline changes, monitor secret
expiry/rotation and review role assignments periodically. Removing the role later
may break releases; validate any narrower replacement before switching.

If broad Dataverse access is unacceptable, pause deployment and obtain a supported
least-privilege deployment design from Microsoft. Do not invent a custom-role
privilege list, treat a successful read as proof of write access, or substitute
a human administrator's cached login.

References:
[Managed Runtime deployment grants and forbidden-write troubleshooting](https://learn.microsoft.com/microsoft-365/copilot-managed-runtime/developer/apps/deploy-managed-apps-github-actions),
[Dataverse role scope and permissions](https://learn.microsoft.com/power-platform/admin/database-security).

### Non-Dataverse

The guide specifies **EnvironmentAdmin** through the Business Application
Platform role-assignment API or the Power Platform for Admins connector's
**Edit Environment Role Assignment** action.

Use the **Enterprise application/service-principal Object ID**, not the app
registration Object ID. Have an authorized environment admin perform the grant
using the official recipe for your tenant and environment.

These are broad documented grants, **not a proven least-privilege design**.
Get administrator/security approval before assigning them. Do not assume
an Azure subscription Contributor role or Azure DevOps/GitHub access authorizes
Managed Runtime deployment.

This does not prove source-clone access to a maker's platform-managed repository,
or grant end users access to SharePoint/other data. The demo has no connectors.

Reference: [official service-principal environment grants](https://learn.microsoft.com/microsoft-365/copilot-managed-runtime/developer/apps/deploy-managed-apps-github-actions).

## 5. Configure GitHub environments as the repository owner

Settings > Environments > create `test` and `prod`.

For each environment, add:

| Name | Kind | Value |
| --- | --- | --- |
| `CMR_APP_ID` | Variable | That stage's dedicated demo app GUID |
| `CMR_ENVIRONMENT_ID` | Variable | That stage's environment GUID |
| `CMR_DEPLOY_ENABLED` | Variable | `false` initially |
| `PP_SP_CLIENT_ID` | Secret | Client ID of that stage's Entra registration |
| `PP_SP_TENANT_ID` | Secret | Directory/tenant ID |
| `PP_SP_CLIENT_SECRET` | Secret | Client secret **Value** |

Client/tenant IDs are identifiers, not passwords; keeping all three auth inputs
as environment secrets makes setup consistent. They are distinct from runtime
app/environment IDs.

An existing GitHub environment named for a tenant does not automatically supply
secrets to `test` or `prod`. GitHub environment secrets are environment-specific.
Create the stage environments and populate their secrets explicitly; do not
rename an existing environment or move credentials without checking its users.

Configure **Prod required reviewers**, prevent self-review where supported,
restrict bypass where supported, and allow only the protected default branch.
Reviewers must validate Test before approving the Prod job.

If required-reviewer protection is unavailable or unconfigured, **do not set
Prod enablement to true**. Naming a YAML environment does not enforce approval.
Protect default-branch changes and require pipeline-code review.

A collaborator with push access may not be able to configure these settings.
The repository owner/admin must complete this step.

## 6. Check toolchain and service routing

The workflows pin Node 24.11.0, CLI 1.0.1 and immutable GitHub/Microsoft action
commits. Offline CLI 1.0.1 packing with legacy version-0.0 configuration has been
locally exercised for this static app; live SP authentication/deployment has not.

The deploy action has a service-cloud input named `cloud`, defaulting upstream
to `test`. This is **not** your deployment stage/environment. Here it is explicitly
set to action `cloud: prod`, while our independent verification uses CLI
`--cloud public`. Runtime app/environment IDs still determine the actual target.
Action/CLI cloud conventions differ; confirm live service routing in the read-only
check and Test deployment before enabling Prod. Do not assume a successful
offline pack proves credentials or service compatibility.

## 7. Run the read-only identity check first

Once workflows are on the default branch:

Actions > **Verify deployment identity (read only)** > Run workflow > select Test.

The workflow verifies all three SP credentials are present and invokes
`ms app info` for your configured app/environment. It checks the exact identity
and artifact-only deployment mode.

It does **not** deploy or prove write permission. If it asks for human login,
stop; do not sign in as yourself, copy a user token cache, or disable SP mode.
Investigate tenant/client/secret expiry, environment grants and version/routing.

Then run it for Prod; the configured reviewer gate should apply before accessing
production secrets. Verify the gate actually waits before any Prod run.

## 8. Release a new committed demo version to Test

After read-only validation and approval to deploy the demo:

1. Set only `test` environment `CMR_DEPLOY_ENABLED` to `true`.
2. Edit/review/merge `examples\hello-runtime\index.html` on the default branch.
3. Actions > **Release latest demo source** > default branch.
4. Keep `include_prod=false`.
5. Inspect build, pack, deployment and independent commit verification.
6. Open the target app and verify the page displays that source SHA and works.

Every dispatch selects its current committed SHA. It does not reuse a fixed
November release. Unsaved edits and new commits made after dispatch aren't part
of that run.

Build runs with no deployment secrets. A second job downloads only its compiled
files and uses a generated no-op build command for `ms-app-pack`; this packages
the existing build, rather than running source build code with deployment credentials.

The action input `app-id` is the **SP client ID**. The actual runtime app ID
comes from the generated target `ms.config.json`. Do not swap these values.

## 9. Include approval-gated Prod

Only after Test deployment, runtime validation, Prod identity check and reviewer
configuration succeed:

1. Set `prod` environment `CMR_DEPLOY_ENABLED` to `true`.
2. Dispatch **Release latest demo source** with `include_prod=true`.
3. That run builds/deploys Test first.
4. Validate that specific Test run's app behavior.
5. Approve the waiting Prod job through the protected environment.

Prod downloads the verified Test release from the **same workflow run**, checks
artifact/test-evidence bindings and payload hashes, changes app/environment
identity in root/stage metadata, then creates a separate Prod ZIP.

Prod does not fetch newer source, rebuild, run npm install, or invoke `ms-app-pack`.
The immutable source SHA and unchanged client/non-configuration hashes follow
the release. The platform deployment commit is a different identifier.

This example starts a new build/Test run when including Prod; it does not provide
a separate "promote workflow run X" dispatch yet.

## 10. Failure and recovery

- Empty output, missing returned platform commit, pending approval or live-commit
  mismatch is **not verified deployment success**. Prod stays blocked.
- The ZIP/provenance is retained before upload; inspect it and the platform state
  if a submission times out or fails ambiguously.
- Do not blindly press "Re-run failed jobs" after a write may have succeeded.
- Concurrency covers this workflow, not other repos or manual app updates.
- Artifact expiry/retention is configured for the demo, not a permanent audit store.
- No global idempotency ledger or automated rollback is implemented.
- App sharing, data isolation and consumer cutover are separate setup concerns.

## 11. Extend to real maker-created apps later

### Intended platform service: onboard once, release repeatedly

The current workflow is a deployment demo with pre-created targets and two
target-ID variables. It is **not yet the scalable onboarding service**.
Creating targets manually and adding per-app GitHub variables is not the intended
operating model for hundreds of apps.

An onboarding request should identify the maker's source app, owner and approved
destination stages. Automation should verify source access, create missing
artifact-only targets once, persist their IDs in a central registry, and reuse
those IDs for ordinary releases. Keep the maker's authoritative source unchanged
unless a source migration is explicitly agreed.

| Registry record | Essential fields |
| --- | --- |
| App | Stable app key, authoritative source binding, source app/environment IDs where applicable, onboarding/source-access state |
| Environment | Stage/environment key, Power Platform environment ID, approved deployment identity reference |
| Target | App key, environment key, runtime app ID, provisioning state |
| Release | App key, exact source SHA, artifact/payload digests, Test verification and approval/deployment evidence |

Credentials remain in an approved secret store, not registry records. GitHub
environments retain stage credentials and reviewer controls; app-specific
destination IDs come from the registry.

A CoE-managed Dataverse registry is a possible customer implementation; storing
registry records in Dataverse does **not** make runtime apps solution-aware.
Do not assume an existing CoE inventory already discovers these apps. A protected
catalog can prototype the schema, but durable provisioning coordination and
release records need an appropriate persistence design before production.
Registry backend selection and implementation are still pending.

Provisioning must serialize requests for each app/environment pair, record intent
before creation, and reconcile ambiguous responses before retrying. An app can
exist even if CLI scaffolding fails. Display names alone are not a unique identity
or proof that a previous create failed. Record/reuse returned app IDs and do not
invent an undocumented server-side idempotency guarantee.

### Does the maker need to share with the service principal?

Possibly, if the supported source-access mechanism uses that principal.
**Do not assume the deployment service principal must also be the source reader.**
Source authorization, Git authentication and target deployment authorization
are separate checks.

Official collaboration/sharing documentation establishes that:

- A maker can grant a user/group **Edit** access. For platform-managed Git this
  includes repository access; it is contributor access, not a read-only grant.
- An authorized collaborator can discover and clone that app.
- For external GitHub repositories, source access must be granted separately in
  GitHub.

The sharing guide describes users/groups and accepts Entra object IDs.
The installed CLI 1.0.1 help goes further: it explicitly advertises service
principals in `ms app share`, identified by their Enterprise application
Object ID, including `--access edit`. This is a candidate source-access route
that does not require repository ownership. The pilot has not yet validated
a live SP Edit grant or unattended Git fetch.

Inspection of published `@microsoft/cmr-cli` **1.0.1** adds another boundary:
`ms app clone` performs app discovery through the CLI, but its Git clone path
configures Git Credential Manager with user OAuth authorize/device endpoints
and offline access. It does not automatically pass the CLI service-principal
token into Git. The share command passes object-ID references to the backend
without establishing which recipient types that backend permits.

Consequently, neither an environment-admin grant nor a successful app-share
response alone proves unattended source access. This source inspection is not
a live permission test and does not prove every possible app-only Git adapter
is unsupported.

### Documented owner route and current CLI association limit

Microsoft's [personal-environment lifecycle guide](https://learn.microsoft.com/microsoft-365/admin/manage/apps/personal-environments-lifecycle-copilot-managed-runtime#step-3-reassign-the-apps)
explicitly accepts **service-principal Object IDs** for `ms admin add owner`.
The caller needs the documented Global Administrator or Power Platform
Administrator authorization. For platform-managed Git, CLI 1.0.1 describes this
as adding backing-repository owners while preserving existing owners and leaving
runtime app roles unchanged. Do not confuse this with granting tenant-admin
permissions to the deployment SP.

However, command availability is not proof that it supports every source app.
On 2026-11-29, a maker-created app reported platform-managed Git and a clone URL,
but the user's owner-add attempt returned:

```text
App <SOURCE_APP_ID> does not have a supported repository association,
so its repository owners can't be changed with this command.
```

Inspection of CLI 1.0.1 identified the exact client-side gate: the owner command
looks up the app and rejects it when `projectId` is absent, **before calling the
repository-owner mutation API**. Read-only comparisons of three pilot source
apps all showed a platform-managed repository/clone URL but no `projectId`.
Only the user's reported owner-add attempt was observed; no mutation was
attempted on the other two apps during this investigation.

This establishes the failing precondition, not why the service/SDK omitted that
association or whether the restriction is intentional. It is not the same as an
owner-write permission denial, and broader roles or `--force` do not bypass this
check. The runtime `projectId` association is not a Power Platform solution.
Do not manufacture one, edit maker configs to add one, or patch the installed
CLI bundle: this command resolves its target from the service, not local config.

The documented owner command is therefore **not yet a validated onboarding path
for these source apps**. Obtain a supported standalone-app ownership route or
CLI/service fix from Microsoft before building automatic ownership assignment
around it. Successful ownership would still leave app-only Git authentication
to be verified separately.

### Development-stage native projects and lifecycle commands

After the user enabled the `projects` and `alm` features, read-only inspection of
CLI 1.0.1 exposed the following capabilities. Both flags are **development-stage**;
their presence is not a production support or migration guarantee.

| Surface | Advertised capabilities |
| --- | --- |
| `ms project` | Create, list and inspect managed projects/apps; build, pack, deploy and inspect build/deployment status |
| `ms project assign` / `unassign` | Project-scoped reader, contributor and owner roles for users, groups and SP Object IDs |
| `ms project add deployment-target` | Register a native Test deployment; the project Prod deployment already exists |
| `ms app add target` | Register native `test`/`prod` targets and write local target configuration overlays |
| `ms app override data-source` | Target-specific bindings to existing connections, with schema-parity validation in the inspected implementation |
| `ms project add/list/remove approval` | Preview controls for native Prod approvers |
| `ms app deploy --target ...` | Select native Test/Prod; tracking may return an ID while approval is pending |

**Safety:** with these capabilities enabled, `ms app deploy` defaults to
`--target prod`. Always select the intended target explicitly.
Native Git-backed deploys select a commit; `--artifact` is valid only for
`repoType: none`. Neither command help nor a selected commit alone proves
byte-identical artifact promotion between stages.

The target-add help exposes target names, not destination environment-ID
mapping. Do not equate native targets with the separate Power Platform
environment/app instances used by the original artifact pilot. Isolation,
existing-app compatibility and supported adoption/migration need validation
before replacing that design. Enabling flags alone does not grant an SP access
or attach an existing standalone maker app to a managed project.

No project/target creation, approval setup, sharing or deployment was performed
while inspecting these commands. Test SP Edit sharing on the actual maker
source first, under an approved grant; it does not depend on adopting these
development-stage project features.

### Source-access acceptance gate

Keep onboarding in a `source-access-pending` state until an approved source
identity can discover the intended app and fetch an exact source revision on
a clean runner with **no human login or copied credential cache**.

For a controlled pilot, first establish supported app-only repository access
with Microsoft, then test its required grant and Git authentication mechanism
against a disposable maker app. A successful test must identify the intended
app/repository and capture a full commit SHA. Do not add broad Graph permissions,
take ownership or share apps with new identities speculatively.

If native platform-Git app-only access is unavailable, an explicitly approved
source-intake process into a governed repository is an alternative. A one-time
human clone is only a snapshot, not an unattended "latest Studio source" feed.
Any ongoing synchronization and source-authority decision must be explicit.
Do not implement pipeline authentication by reusing a human token cache.

References:
[Share apps and contributor repository access](https://learn.microsoft.com/microsoft-365/copilot-managed-runtime/developer/apps/share-app),
[Collaborate on a maker-created app](https://learn.microsoft.com/microsoft-365/copilot-managed-runtime/developer/apps/collaborate-on-app).

For a Studio/Cowork app, first prove source access to its actual platform-managed
Git repo and capture the latest committed revision under an approved identity.
The deployment SP grant alone does not establish that capability.

Do not call a GitHub copy "latest Studio source" unless an explicit, validated
sync/intake mechanism updates it. Connector/schema mappings and protected
generated code need app-specific handling outside this static demo.

Real app code, artifacts and configuration may expose tenant/customer data.
Public workflow logs and downloadable artifacts make this repo suitable only
for approved public demonstration content.
