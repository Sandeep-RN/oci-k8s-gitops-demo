# 0028. Platform applications in their own Argo CD project

Status: Accepted (2026-12-08). Decided by the owner on 2026-11-29 (decisions D1 to D4 of the C10 design note); built and checked live from 2026-12-01 to 2026-12-08 (gitops PRs #132 to #148). Extends ADR 0023. Item C10 of the 2026-11-13 review, demo issue #282. The identity-based part of decision D3 is **not decided** (see below).

## Context
ADR 0023 fenced the workload app with an AppProject (`demo`), and ADR 0025 added `oncall` for the second app. The eight platform apps used Argo CD's built-in `default` project, which allows any repository, any namespace and any kind. A typo in a destination, a chart upgrade that starts shipping a new kind, or a platform app that renders an Argo CD Application would have been applied without a question.

What the eight apps deploy was read from the live Applications on 2026-11-29: four source repositories (the gitops repo and three Helm chart repositories), five namespaces (cert-manager, external-dns, monitoring, kube-system, oncall-assistant), eight cluster-scoped kinds and the namespaced kinds listed below. The live list misses things that exist only at sync time, such as cert-manager's PostSync hook Job, so CI also renders each app and checks what it would apply.

## Decision
- **One project, `platform`, with exact lists.** The four repositories, the five namespaces, eight cluster-scoped kinds (CustomResourceDefinition, ClusterRole, ClusterRoleBinding, the two webhook configuration kinds, Namespace, ClusterIssuer, PriorityClass) and 22 namespaced kinds. Of the 22, 17 are kinds the apps really deploy and 5 are view-only (Pod, PersistentVolumeClaim, ReplicaSet, StatefulSet, ControllerRevision). The view-only kinds were added on 2026-12-01 after the first move: Argo CD v3.5.6 drops from its resource tree any child object that the project does not whitelist, so the app lost its ReplicaSets and Pods in the UI (and the blackbox exporter's image from the status summary). Health was not affected. CI still refuses these five kinds in a platform app's rendered manifests, so they cannot be deployed by it. There is no `argoproj.io` kind in any list, so a platform app cannot create Applications or AppProjects. The project has sync wave -2, before every app that uses it.
- **The root (`root-k3s`) and Argo CD's own Application (`argocd`) stay in `default`**, and `default` stays the built-in, unrestricted, unmanaged project. A project that is defined in Git can lock the root out of syncing the commit that fixes it, and `default` is not in Git. Argo CD's own app writes Argo CD's RBAC, so a project around it is no boundary and could only block Argo CD's own upgrades. CI refuses any other Application that names `default`.
- **CI enforces it** (`validate.yml` in the gitops repo): the lists of `platform`, `demo` and `oncall` are pinned inline, no other AppProject may exist, and every object a platform app renders (Helm hooks and CRDs included) must be a permitted kind in a permitted namespace. CI keeps its own list of cluster-scoped kinds, because it has no cluster to ask. A list `NOT_YET_MOVED` let each app be checked against `platform` before its move; it is now empty.
- **Moved one app per PR**, each a two-line change (`spec.project` and the entry in `NOT_YET_MOVED`), smallest first, the edge last: blackbox-exporter, cert-manager-issuers, oncall-assistant-guardrails, external-dns, sealed-secrets, cert-manager, monitoring, traefik-config (gitops #134 to #148). Link-shortener stays in `demo` and oncall-assistant in `oncall`.
- **A scope check on auto-merging bump PRs is accepted** (decision D3, first half), built as C10-10 in the gitops repo: a tag-bump PR may change one image tag line and nothing else. It stops a buggy bump job; it does not stop someone who holds the token, because that person picks the branch name.

## What was checked, and what it proves
Each move was verified after Argo CD synced the merge commit: the root app's revision was the merge SHA, the moved app was Synced and Healthy with no conditions and the new project, the same objects with identical UIDs, the same pods and 0 restarts. A move triggers no sync, so nothing is recreated. Rollback was a one-line revert (the PR's Revert button; a revert branch pushed before a squash merge diffs as empty and does nothing).

Because a move starts no sync, the project was exercised by a real sync only for cert-manager, whose hooks run only inside one. After the move the owner pressed Sync once (apply only, no prune); the hook Job (the startup API check) Succeeded on 2026-12-08 at 17:07Z. The other apps will first meet the project at their next real sync (a chart bump or a change in Git).

## What this does not prove
- **Hooks of the other apps, without a sync.** Only cert-manager's hooks have run under the project. For the rest, CI's render check is the evidence, not a live sync. A moved app that has not synced since is unproven live.
- **A fresh bootstrap.** Nobody has rebuilt the cluster with the project in place. The wave -2 annotation is meant to create the project before its apps, but that has not been run (unverified). The next rebuild drill is the proof.
- **That a project stops a malicious committer to `main`.** It does not (see Consequences).
- Not verified: that a token without GitHub's Workflows permission cannot change the CI pins in `validate.yml`. This is GitHub's documented rule and was not tested here, so it is not relied on.
- Not verified: whether Argo CD normalises a `sourceRepos` string against an Application's `repoURL`. The strings were copied exactly (external-dns has a trailing slash) and every app synced, but the normalisation rule was not read.
- Not verified: that the bundled Traefik chart has an `extraObjects` value (the reason for one project, below). The upstream chart has had one for years.

## Options considered
- **Two projects**, one for apps without RBAC (issuers, blackbox, guardrails, traefik-config) and one for controllers. Rejected (D1): `traefik-config` writes a HelmChartConfig, and k3s's Helm controller, which runs with cluster-admin, renders whatever the chart's values ask for, so the "low-privilege" project would not be low-privilege.
- **An empty `default` and a separate `bootstrap` project** for the root and Argo CD. Rejected (D2): a second manual apply in the bootstrap runbook, and the bootstrap project would carry the same lock-out risk. A CI rule achieves the same "new apps cannot land in the open project" at review time.
- **Move the root and Argo CD into `platform` too.** Rejected: lock-out risk for the root, and no added boundary for either (above).
- **Keep the list exact, without the five view-only kinds** (option A on 2026-12-01). Rejected by the owner (option B): the UI and the status summary lost the apps' children for no security gain, since CI refuses those kinds in a render.
- **A blacklist** of dangerous kinds. Rejected: a chart upgrade that adds a kind would slip in. A whitelist makes it a CI failure and a visible change.
- **CODEOWNERS with a required review.** Not chosen: with one human it cannot be satisfied without admin bypass, so it adds clicks and no protection.

## Consequences
- A project never deletes anything: a refused object makes the sync fail and the live object stays. A too-narrow project is therefore a failed sync, and a revert is the rollback.
- A chart upgrade that adds a kind needs a project change in the same PR, and CI says so.
- **The project fences mistakes; it is not a security boundary.** It must allow ClusterRole and ClusterRoleBinding (cert-manager, external-dns, monitoring and Sealed Secrets need cluster RBAC), and traefik-config's HelmChartConfig is rendered by k3s's own Helm controller. A hostile commit to `main` could grant itself anything. Review of the gitops repo (required PR, linear history, the `validate` and `gitleaks` checks) is the boundary.
- Loosening a project is a two-file change (the project and the CI pin), which shows in review. The tag-bump token (ADR 0009) can still open and auto-merge a PR that does both, and `validate` would pass. That is the gap the scope check narrows.
- **Open, decided together with C9 (#278, a GitHub App instead of the personal token):** whether to require one approval on `main` with the bump app on the bypass list, and a scope check keyed on the bump app's identity instead of a branch name. The first thing to check is that a required approval would not force the owner to use admin bypass to merge their own PRs. Until then this is a proposal, not a decision.
- Argo CD v3.5.6 shows only whitelisted kinds in a project's resource tree, hence the five view-only kinds. A future Argo CD upgrade may change this (unverified).

## At scale
One project per owning team, with SSO-backed project roles; ApplicationSets to generate the apps; sync windows on the edge; charts from an OCI registry pinned by digest (today they are pinned by version, so a re-published chart version would be accepted, and `sourceRepos` does not cover kustomize remote bases such as Argo CD's own install). Tenants that must not affect each other get their own Argo CD or cluster, not only a project.
