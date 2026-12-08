# Grafana dashboards

Every dashboard of the lab, by Grafana folder. Each one has a "How to read" panel at the top, a description on
every panel (what it shows, what normal and bad look like, where the formula comes from), an **Active alerts for
this service** table right below it (firing and pending alerts, same filter as the alert annotations) and annotations
for firing alerts and container restarts. Details per service — exported metrics, panel formulas and their sources, panels that
are expected to be empty, gaps — are in the group files linked below.

## How dashboards are shipped

- One JSON file per dashboard in `helm-charts/monitoring/monitoring-raw/dashboards/<folder>/<name>.json`;
  monitoring-raw turns each file into a ConfigMap `dashboard-<folder>-<name>` (label `grafana_dashboard: "1"`,
  annotation `grafana_folder`), and the Grafana sidecar files it under that folder. Add a dashboard = add a file.
- kube-prometheus-stack's own dashboards (kubernetes-mixin, node-exporter, etcd, CoreDNS, Prometheus, Alertmanager,
  Grafana overview) land in folder "Kubernetes" (`grafana.sidecar.dashboards.annotations`).
- UIDs are `hl-<folder>-<name>`. "(official)" / "/ Official" dashboards are upstream ones, pinned to the installed
  version and adapted to this lab's labels (source and revision in their description); the others are curated.
- Check every query against the live Prometheus before pushing:
  `scripts/check-dashboard.py helm-charts/monitoring/monitoring-raw/dashboards/*/*.json` (needs a port-forward to
  `svc/kps-prometheus` on 19090). 0 errors is required; EMPTY results must be explained in the group file.

## Where alerts are seen

Alertmanager notifies only about the external hosts sv-k00 and sv-fs00 (warning and critical, to a Telegram group:
`alerting.telegram` in `environment.yaml`). Everything else goes to the `null` receiver on purpose. All alerts
still evaluate in Prometheus and are seen in Grafana: the *Active alerts for this service* table of each service
dashboard, and **Observability → Alerts overview** (`hl-observability-alerts`) for the whole lab: counts by severity,
every active alert with how long it has been active (`time() - ALERTS_FOR_STATE`), history by severity/namespace, an
alert timeline and the most frequent alerts in the range. Its EMPTY panels mean no alert is firing.

## Kubernetes — [kubernetes.md](kubernetes.md)

| Dashboard | Kind | UID | File |
|-----------|------|-----|------|
| Cluster add-ons | curated | `hl-kubernetes-addons` | `kubernetes/addons.json` |
| Cluster health: node & capacity | curated | `hl-kubernetes-cluster-health` | `kubernetes/cluster-health.json` |
| Control plane | curated | `hl-kubernetes-control-plane` | `kubernetes/control-plane.json` |
| kube-prometheus-stack (27 dashboards) | official | chart | `kube-prometheus-stack` |

## External hosts

Hosts outside the clusters, scraped over Tailscale (ScrapeConfig `external-hosts`, `cluster="external"`). CPU, memory and
network of each one: *Node Exporter / Nodes*. "never" in the Dropbox panels means no such run was recorded yet.

| Dashboard | Kind | UID | File |
|-----------|------|-----|------|
| File server (sv-fs00) | curated | `hl-hosts-fileserver` | `hosts/fileserver.json` |
| Physical server (sv-k00) | curated | `hl-hosts-sv-k00` | `hosts/sv-k00.json` |

## Networking & Ingress — [networking.md](networking.md)

| Dashboard | Kind | UID | File |
|-----------|------|-----|------|
| Calico Felix (official) | official | `hl-networking-calico-felix` | `networking/calico-felix.json` |
| Calico Typha (official) | official | `hl-networking-calico-typha` | `networking/calico-typha.json` |
| Calico dataplane | curated | `hl-networking-calico` | `networking/calico.json` |
| Ingress / Gateway | curated | `hl-networking-gateway` | `networking/gateway.json` |
| Istio Control Plane (official) | official | `hl-networking-istio-control-plane` | `networking/istio-control-plane.json` |
| Istio Mesh (official) | official | `hl-networking-istio-mesh` | `networking/istio-mesh.json` |
| Istio Ztunnel (official) | official | `hl-networking-istio-ztunnel` | `networking/istio-ztunnel.json` |
| Mesh / istiod & ztunnel | curated | `hl-networking-mesh` | `networking/mesh.json` |
| MetalLB & external-dns | curated | `hl-networking-metallb-external-dns` | `networking/metallb-external-dns.json` |

## Security & Identity — [security.md](security.md)

| Dashboard | Kind | UID | File |
|-----------|------|-----|------|
| cert-manager | curated | `hl-security-cert-manager` | `security/cert-manager.json` |
| Dependency-Track (official) | official | `hl-security-dependency-track-official` | `security/dependency-track-official.json` |
| Dependency-Track | curated | `hl-security-dependency-track` | `security/dependency-track.json` |
| DefectDojo | curated | `hl-security-defectdojo` | `security/defectdojo.json` |
| External Secrets (official) | official | `hl-security-external-secrets-official` | `security/external-secrets-official.json` |
| External Secrets | curated | `hl-security-external-secrets` | `security/external-secrets.json` |
| Harbor (official) | official | `hl-security-harbor-official` | `security/harbor-official.json` |
| Harbor | curated | `hl-security-harbor` | `security/harbor.json` |
| Keycloak capacity planning (official) | official | `hl-security-keycloak-capacity` | `security/keycloak-capacity.json` |
| Keycloak troubleshooting (official) | official | `hl-security-keycloak-troubleshooting` | `security/keycloak-troubleshooting.json` |
| Keycloak | curated | `hl-security-keycloak` | `security/keycloak.json` |
| Kyverno (official) | official | `hl-security-kyverno-official` | `security/kyverno-official.json` |
| Kyverno | curated | `hl-security-kyverno` | `security/kyverno.json` |
| Vault | curated | `hl-security-vault` | `security/vault.json` |

## Observability — [observability.md](observability.md)

| Dashboard | Kind | UID | File |
|-----------|------|-----|------|
| Alertmanager | curated | `hl-observability-alertmanager` | `observability/alertmanager.json` |
| Alerts overview | curated | `hl-observability-alerts` | `observability/alerts.json` |
| Grafana | curated | `hl-observability-grafana` | `observability/grafana.json` |
| Loki | curated | `hl-observability-loki` | `observability/loki.json` |
| OpenTelemetry Collectors | curated | `hl-observability-otel-collectors` | `observability/otel-collectors.json` |
| OpenTelemetry Operator & OBI | curated | `hl-observability-otel-operator` | `observability/otel-operator.json` |
| Prometheus Operator | curated | `hl-observability-prometheus-operator` | `observability/prometheus-operator.json` |
| Prometheus | curated | `hl-observability-prometheus` | `observability/prometheus.json` |
| Tempo | curated | `hl-observability-tempo` | `observability/tempo.json` |

## GitOps & Platform — [platform.md](platform.md)

| Dashboard | Kind | UID | File |
|-----------|------|-----|------|
| Argo CD / Operations | curated | `hl-platform-argocd-ops` | `platform/argocd-ops.json` |
| Argo CD / Official | official | `hl-platform-argocd` | `platform/argocd.json` |
| Argo Events / Operations | curated | `hl-platform-argo-events-ops` | `platform/argo-events-ops.json` |
| Argo Rollouts / Operations | curated | `hl-platform-argo-rollouts-ops` | `platform/argo-rollouts-ops.json` |
| Argo Rollouts / Official | official | `hl-platform-argo-rollouts` | `platform/argo-rollouts.json` |
| Argo Workflows / Operations | curated | `hl-platform-argo-workflows-ops` | `platform/argo-workflows-ops.json` |
| Argo Workflows / Overview (mixin) | community (mixin) | `hl-platform-argo-workflows` | `platform/argo-workflows.json` |
| KEDA / Operations | curated | `hl-platform-keda-ops` | `platform/keda-ops.json` |
| KEDA / Official | official | `hl-platform-keda` | `platform/keda.json` |
| Velero / Backups | curated | `hl-platform-velero-ops` | `platform/velero-ops.json` |
| Velero / Official | official | `hl-platform-velero` | `platform/velero.json` |

## Databases — [databases.md](databases.md)

| Dashboard | Kind | UID | File |
|-----------|------|-----|------|
| CloudNativePG / Official | official | `hl-data-cnpg` | `data/cnpg.json` |
| PostgreSQL / Clusters | curated | `hl-data-postgresql` | `data/postgresql.json` |

## AI & GPU — [ai.md](ai.md)

| Dashboard | Kind | UID | File |
|-----------|------|-----|------|
| GPU (GeForce GT 740) | curated | `hl-ai-gpu` | `ai/gpu.json` |
| LLM (llama.cpp) | curated | `hl-ai-llm` | `ai/llm.json` |
| MCP servers | curated | `hl-ai-mcp-servers` | `ai/mcp-servers.json` |
