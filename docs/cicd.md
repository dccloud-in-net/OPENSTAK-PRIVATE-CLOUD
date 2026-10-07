# Checks, plan review and deployment

The [source workflow](../.github/workflows/checks.yml) runs on pull requests,
pushes to main and manual requests. It has read-only repository permissions and
no cloud credentials. It installs pinned tool versions, checks all roots and
their local modules in disposable copies, runs explicit mock-provider plans and
Python tests, and scans Terraform and Python source. Third-party actions are
pinned to verified commits. Temporary data is removed by the check runner.

Run the same checks locally with Python 3.13, Terraform 1.14.3, TFLint 0.61.0,
Checkov 3.2.500 and Bandit 1.9.4:

```sh
python3 -B scripts/check.py
bandit -r python scripts -f json
```

The workstation can use its existing verified provider package as a standard
filesystem mirror through `--provider-mirror`. Other hosts use signed registry
downloads and the committed lockfiles. A failed or missing check is not a pass.
Mock plans validate configuration; they do not exercise service policies or
provision resources. OpenTofu and the hosted Linux workflows remain untested
until actual runs provide evidence.

The workflow scanner's blanket dispatch-input check is narrowly waived for the
fixed root selector, which is a build entry point and is independently validated
against four allowed roots. No endpoint, credential, backend value or free-form
command can be supplied through that dispatch input. Python scanner waivers are
limited to the environment password-field name and fixed argument-list native
subprocess calls; all have inline reasons. No severity threshold hides other
findings. Scanner coverage does not establish live policy enforcement.

## Connected plan workflow

[The manual plan workflow](../.github/workflows/plan.yml) has no automatic apply
step. It checks source before accessing credentials, accepts only a selected
root on the default branch, and uses a protected environment named
`openstack-<root>-plan`. Configure one state and credential scope per environment.
For multiple projects or regions, establish separate scopes/workflows rather
than reusing a tenant state through arbitrary request inputs.

The repository must be private. Configure required reviewers and permitted
deployment branches on each environment. Do not grant plan credentials to pull
request jobs. Environment protection and repository access must be verified by
the repository owner; they are not created by these files. GitHub documents
[environment protection](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments)
and [artifact access](https://docs.github.com/en/actions/how-tos/writing-workflows/choosing-what-your-workflow-does/storing-and-sharing-data-from-a-workflow).

The protected environment supplies:

| Setting | Purpose |
| --- | --- |
| CONNECTED_PLAN_ENABLED=true | Approved cloud-connected reads for this scope. |
| BACKEND_CONTROLS_VERIFIED=true | Verified encryption, access, locking, history and independent recovery. |
| PLAN_ARTIFACT_CUSTODY_APPROVED=true | All repository readers are permitted to access this scope's sensitive review artifact. |
| S3_BACKEND_CONFIG_JSON | Nonsecret approved bucket/key/region, explicit HTTPS S3 endpoint, encrypt=true and use_lockfile=true; only the documented restricted backend fields are accepted. |
| OPENSTACK_CLOUDS_YAML secret | Approved cloud profile with verified HTTPS auth and service endpoints, trusted CA and scope. |
| TF_VALUES_JSON secret | Reviewed root input values, including execution evidence, selected cloud and region. |
| STATE_ACCESS_KEY_ID / STATE_SECRET_ACCESS_KEY secrets | Separate state-service credentials through standard environment variables. |
| STATE_SESSION_TOKEN secret | Optional state-service session token. |

No S3 service, endpoint or bucket has been selected. A future OpenStack object
storage service needs independently verified S3 and conditional-lock behavior;
Swift advertisement alone is insufficient. The workflow refuses to connect until
the protected approvals and values exist. Local development state is not used
by this production-capable workflow.

CI copies source and modules into private runner storage and explicitly selects
the S3 backend there. This is a new scope, not automatic migration of local state.
Adopting existing state requires a separate reviewed migration. The committed
roots retain the approved local development backend. Provider debug/CLI injection
and inherited credentials are cleared; only explicit state credentials and the
private approved cloud file are supplied for planning.

The plan and plan JSON are scanned in private runner storage. A successful job
retains only `approved.tfplan`, `review.txt` and a commit/root/version/hash
manifest for one day as a deliberately sensitive review artifact. Credentials,
backend inputs, plan JSON, working data and private logs are removed on success
and failure. Repository permissions must match the state scope; if artifact
custody cannot be approved, use the restricted local review procedure instead.

Image registration requires approved staged bytes with a matching digest. This
workflow does not fetch images, upload private image artifacts or deliver
application configuration. Stage identical verified bytes through an approved
mechanism before planning/applying that operation, or perform it with the
restricted native procedure. No credential or application secret belongs in the
root input values.

## Human review and native apply

Confirm the successful workflow, repository, selected root, source commit,
Terraform version, manifest and plan digest. Review the restricted text and
binary plan, especially identity grants, quota changes, routing, resource
replacement and destruction. Agree a concrete approval reference and deployment
window. Never approve an apply merely because source tests passed.

Use the exact reviewed commit, root/module source, input files, provider lockfile,
approved cloud and S3 backend. Initialize a private working-data directory with
the same backend settings and Terraform 1.14.3. Check the downloaded plan digest
against the manifest before applying. Reviewers must have access to the full
sensitive plan; redacted terminal text is not the entire snapshot.

After explicit approval, the operator runs the native saved-plan command:

```sh
umask 077
: "${ROOT:?Select the approved root}"
: "${APPROVED_PLAN:?Select the verified restricted saved plan}"
terraform -chdir="terraform/$ROOT" apply "$APPROVED_PLAN"
```

Initialize that root with the reviewed S3 backend selection in an isolated source
copy, as the workflow did. Do not apply a remote plan from an unmodified local
backend root or use a fresh plan in place of the approved file. Terraform rejects
a stale saved plan when state changed; generate and review a new plan rather than
bypassing the check. No workflow automatically applies, destroys or force-unlocks.

Run approved postdeployment API, RBAC, quota, traffic, encryption, monitoring and
recovery checks. Remove downloaded plans and private inputs when their approved
retention ends. Deployment and connected CI evidence remain outstanding.
