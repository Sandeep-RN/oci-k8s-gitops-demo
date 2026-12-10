# Known limits and what comes next

As of 2026-11-14 (the OKE rows updated 2026-11-16, the rebuild rows 2026-11-21, the open work 2026-11-23, next steps 7 to 13 on 2026-11-30, step 15 on 2026-12-08). This page lists what is still open, what the project does
not do, what I would do next, and what would change for a real production
system. It is the other half of the [README](../README.md).

## Open work

| Item | Issue | State |
|---|---|---|
| Prove the OKE teardown stopped the bill (next-day Cost Analysis); the OKE target was destroyed and the quotas tightened on 2026-11-15 | [#13](https://github.com/Sandeep-RN/oci-k8s-gitops-demo/issues/13), [#113](https://github.com/Sandeep-RN/oci-k8s-gitops-demo/issues/113) | Done: destroyed 2026-11-15; Cost Analysis showed SGD 0.00 on each day from 2026-11-16 to 2026-11-22; both issues closed |
| Rebuild the k3s cluster on the same VM from Git, the key backup and the data backup | [#57](https://github.com/Sandeep-RN/oci-k8s-gitops-demo/issues/57) | Done 2026-11-20/21: 20 min 36 s from the uninstall to the data restored ([evidence](evidence/rebuild-proof-2026-11-21.md)). The VM itself was not rebuilt |
| Final README pass and a 3-minute video | [#58](https://github.com/Sandeep-RN/oci-k8s-gitops-demo/issues/58) | README done 2026-11-23; the video is still to record |
| Count the sealing keys after each renewal on k3s; a second key needs a new backup | [sealed-secrets](runbooks/sealed-secrets.md) | Done 2026-11-23: a second key was found and both were backed up; next count about 2026-12-23 |
| Alerts on k3s for certificate expiry, Traefik 5xx and a full disk (next step 11) | [#140](https://github.com/Sandeep-RN/oci-k8s-gitops-demo/issues/140) | Done 2026-11-23: six alerts with runbook sections, unit-tested and loaded live; none has fired on the cluster |
| Live checks on k3s: Prometheus memory, the Traefik ServiceMonitor, volume stats | [#141](https://github.com/Sandeep-RN/oci-k8s-gitops-demo/issues/141) | Done 2026-11-21: all under their estimates, the target is up, and volume stats report the node's disk ([evidence](evidence/k3s-live-checks-2026-11-21.md)) |

## Known limits

These are accepted, each for a reason that is written down.

| Limit | Why it is accepted | ADR |
|---|---|---|
| One node. A reboot, a k3s upgrade or a Traefik restart is an outage | The constraint is $0 a month. Multi-node behaviour was shown on OKE | [0001](adr/0001-single-node-k3s-on-always-free-a1.md), [0022](adr/0022-moving-the-demo-from-oke-to-k3s.md) |
| One PostgreSQL replica on the node's disk. Up to 24 hours of data can be lost. Recovering the cluster and its data took 20 min 36 s once, from a backup taken minutes earlier | Nightly dumps with a tested restore fit a demo. Measured in #57 ([evidence](evidence/rebuild-proof-2026-11-21.md)) | [0007](adr/0007-postgres-statefulset-with-dump-backups.md) |
| The public address is the node's own, sealed into the cluster by hand | The node is never destroyed, so the address does not change in practice | [0022](adr/0022-moving-the-demo-from-oke-to-k3s.md) |
| If the monitoring stack itself dies, nothing pages | The outside probe still runs, but only every few hours | [0019](adr/0019-in-cluster-synthetic-redirect-probe.md) |
| Backups use the node's identity, so any pod on the node could add objects to the backup bucket | The identity is write-only: it cannot read, overwrite or delete a backup | [0017](adr/0017-backup-auth-instance-principals-write-only.md) |
| No logs are kept beyond the pods' own | A log stack was cut for memory and time | [0011](adr/0011-workflow-and-scope.md) |
| No autoscaling and no load test | Both were first in the cut order | [0011](adr/0011-workflow-and-scope.md) |
| The `platform` Argo CD project is a fence against mistakes, not a security boundary: it must allow cluster RBAC, so a hostile commit to `main` could still grant itself anything. Whether to require an approval on `main` is open (decided with #278) | Review of the gitops repo is the boundary; CI pins the project lists and checks every rendered object against them | [0028](adr/0028-platform-applications-in-their-own-argo-cd-project.md) |

## Next steps

These come from a review of all three repos on 2026-11-13, in the order I
would take them. Items marked Done were finished on 2026-11-13 or 2026-11-14;
the others are not started.

**Small, with no effect on the running site**

1. Done: `scripts/seal-link-tokens.sh` (gitops repo) writes to the k3s
   overlay (issue #171). It wrote to the OKE overlay, so a token change made
   as documented did not reach the live site.
2. Done: a mistaken delete is kept away from the database (issue #158).
   Removing the app's ArgoCD Application file would have deleted its namespace,
   and the database's volume claim with it. The Namespace is now marked so
   ArgoCD never deletes it, checked on the live cluster.
3. Done: CI for this repo (`.github/workflows/checks.yml`, issue #3) runs
   `terraform fmt`, `validate` and `test` for the four roots, shellcheck, and
   the offline script test.
4. Done, in a different way (issue #159): with three merges in quick
   succession, the change filter could skip the middle one. On `main`, the
   app's CI now compares the commit with the one that is deployed, not with the
   previous push, so a skipped run cannot hide a code change.
5. Partly done: Dependabot proposes updates for Actions (all three repos),
   Terraform providers and pre-commit hooks (this repo), and Python packages and
   the base image (app repo), issue #161. Not done: chart and image versions in
   the gitops repo, the base image pinned by digest, Python packages pinned with
   hashes.
6. Done: a secret-scan rule for public IPv4 addresses (`public-ipv4` in each
   repo's `.gitleaks.toml`, issue #167). IPv6 is not covered.

**Changes the running cluster (each needs a live check)**

7. NetworkPolicies: default deny in the app's namespace, then allow Traefik,
   Prometheus, the probe and the database paths. Block the cloud metadata
   address for every pod except the backup job. k3s ships a NetworkPolicy
   controller and nothing disables it on this node, but enforcement was
   tested and passed on 2026-11-30 (gitops #128; the test was removed in gitops
   #129 and #130; result recorded on #283). The policies themselves are still to
   be built; none is applied to a live namespace
   ([evidence](evidence/k3s-live-checks-2026-11-21.md)). [#283](https://github.com/Sandeep-RN/oci-k8s-gitops-demo/issues/283).
8. Pod Security labels on the namespaces. The workloads already run as
   non-root, read-only, with all capabilities dropped. [#281](https://github.com/Sandeep-RN/oci-k8s-gitops-demo/issues/281).
9. A dead man's switch: send the `Watchdog` alert to a heartbeat service.
   [#284](https://github.com/Sandeep-RN/oci-k8s-gitops-demo/issues/284).
10. Done 2026-11-29 ([#279](https://github.com/Sandeep-RN/oci-k8s-gitops-demo/issues/279)): a 5 s `preStop` sleep, a 15 s shutdown
    timeout and shutdown tests for the backend. One rollout with the change
    answered 1,646 of 1,646 requests; an earlier one without the sleep failed 7
    of 2,039. One run at a low rate, with short requests.
11. Done 2026-11-23 ([#140](https://github.com/Sandeep-RN/oci-k8s-gitops-demo/issues/140)):
    alerts for certificate expiry and for a full disk on the `local-path`
    volumes. The volumes report the node's filesystem, not their own size, so
    the disk alert is a node-filesystem alert.
12. Partly done 2026-11-29 ([#277](https://github.com/Sandeep-RN/oci-k8s-gitops-demo/issues/277)): both platforms are scanned before the
    push, and CI checks that the pushed layers are the scanned ones. Not done:
    signing the image and attaching an SBOM.
13. A GitHub App instead of a personal access token for the tag-bump pull
    request. [#278](https://github.com/Sandeep-RN/oci-k8s-gitops-demo/issues/278).
14. A load test, to find what breaks first on 2 OCPU.
15. Done 2026-12-08 ([#282](https://github.com/Sandeep-RN/oci-k8s-gitops-demo/issues/282)): the eight platform apps moved out of
    the `default` Argo CD project into `platform`, one PR each, each checked live
    (same objects, 0 restarts). Not proven: hooks of the apps other than
    cert-manager, and a fresh bootstrap. Left open: a required approval on `main`
    and an identity-based bump check, decided with [#278](https://github.com/Sandeep-RN/oci-k8s-gitops-demo/issues/278) ([ADR 0028](adr/0028-platform-applications-in-their-own-argo-cd-project.md)).

## What would change at scale

Each ADR ends with an "At scale" section. In short:

- **Cluster:** three or more nodes across availability domains with a managed
  control plane, so a drain or a node failure is not an outage.
- **Data:** a managed PostgreSQL, or an operator with replicas and continuous
  WAL archiving, for a recovery point of minutes instead of a day.
- **Edge:** a load balancer that keeps client IPs and a reserved address,
  instead of one node's own. Rate-limit state shared between replicas, or
  moved to a CDN or WAF.
- **Delivery:** promotion between environments (today one image tag in the
  base reaches every cluster at once), progressive rollouts, one ArgoCD
  project per team.
- **Secrets:** a managed secret store with workload identity, and keys per
  cluster.
- **Infrastructure:** `terraform plan` in CI with short-lived cloud identity,
  drift detection, shared modules instead of four copies of the provider
  block.
- **Observability:** SLO rules from a generator instead of long raw windows,
  long-term metric storage, logs and traces, and paging with escalation
  instead of one chat channel.
- **Cost:** quotas per team as hard caps, budgets per cost centre, and an
  automated response to a budget event.
