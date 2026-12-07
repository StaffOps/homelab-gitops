#!/usr/bin/env bash
# Render a platform app the way Argo CD does and check it, without touching the cluster.
#
#   scripts/render-app.sh --list                 apps (helmfile directories under helm-charts/)
#   scripts/render-app.sh <path>                 e.g. monitoring, cert-manager, argo
#   scripts/render-app.sh <path> --out <file>    keep the rendered manifests
#   scripts/render-app.sh <path> --env vps       render another helmfile environment (VPS k3s, ADR 0008)
#   scripts/render-app.sh --all                  render every app, plus env vps where a helmfile declares it
#
# Runs "helmfile template --include-crds" (the plugin's HELMFILE_TEMPLATE_OPTIONS) with the Prometheus and
# Gateway API capabilities. For argo it renders releases argo-cd + argo-cd-raw (the root Application's
# selectors). Checks: render succeeds, every document parses, no unpinned images, no Secret with literal
# data, no Argo CD expression left escaped, ApplicationSet templates reach Argo CD unrendered.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CHARTS="$ROOT/helm-charts"
API_ARGS='--api-versions monitoring.coreos.com/v1 --api-versions monitoring.coreos.com/v1/PrometheusRule --api-versions monitoring.coreos.com/v1/ServiceMonitor --api-versions gateway.networking.k8s.io/v1 --api-versions cert-manager.io/v1 --api-versions external-secrets.io/v1 --api-versions metallb.io/v1beta1'

fail() { echo "✘ $*" >&2; exit 1; }

list_apps() {
    (cd "$CHARTS" && find . -name helmfile.yaml.gotmpl) | sed 's|^\./||; s|/[^/]*$||' | sort -u
}

case "${1:-}" in
    --list) list_apps; exit 0 ;;
    --all)
        rc=0
        for app in $(list_apps); do
            echo "=== $app"
            "$0" "$app" >/dev/null 2>"$(mktemp)" && echo "✔ $app" || { echo "✘ $app"; rc=1; }
            if grep -qE '^    vps:$' "$CHARTS/$app/helmfile.yaml.gotmpl"; then
                "$0" "$app" --env vps >/dev/null 2>"$(mktemp)" && echo "✔ $app (vps)" || { echo "✘ $app (vps)"; rc=1; }
            fi
        done
        exit $rc
        ;;
    "") fail "usage: scripts/render-app.sh <path> [--out <file>] | --list | --all" ;;
esac

APP="$1"
DIR="$CHARTS/$APP"
[ -f "$DIR/helmfile.yaml.gotmpl" ] || fail "no helm-charts/$APP/helmfile.yaml.gotmpl (apps: $(list_apps | tr '\n' ' '))"
OUT=""
ENV="default"
shift
while [ $# -gt 0 ]; do
    case "$1" in
        --out) OUT="${2:?--out needs a file}"; shift 2 ;;
        --env) ENV="${2:?--env needs a name}"; shift 2 ;;
        *) fail "unknown option $1" ;;
    esac
done

for t in helmfile helm yq; do command -v "$t" >/dev/null || fail "$t not found"; done

umask 077
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
RENDER="$TMP/render.yaml"

SELECTORS=()
[ "$APP" = "argo" ] && SELECTORS=(--selector name=argo-cd --selector name=argo-cd-raw)

echo "Rendering helm-charts/$APP (environment $ENV)…"
if ! (cd "$DIR" && helmfile --environment "$ENV" "${SELECTORS[@]}" template --include-crds --args "$API_ARGS" >"$RENDER" 2>"$TMP/err"); then
    # every release disabled in this environment (a VPS-only app on k8s01): nothing to deploy, not an error
    if grep -q 'no releases found that matches' "$TMP/err"; then
        : >"$RENDER"
    else
        grep -vE 'Adding repo|has been added|already exists|Building dependency|Templating release' "$TMP/err" |
            grep -viE 'password|token' | tail -25 >&2
        fail "render failed"
    fi
fi

# An environment with every release disabled (a VPS-only app on k8s01) renders nothing: that is fine
if ! grep -q "[^[:space:]]" "$RENDER"; then echo "(environment $ENV renders nothing)"; echo; echo "✔ helm-charts/$APP renders ($ENV)"; exit 0; fi
yq -e '.' "$RENDER" >/dev/null 2>&1 || fail "rendered output is not valid YAML"

images() {
    # helm test hooks are skipped: Argo CD never applies them
    yq -N 'select(.kind != "CustomResourceDefinition") | select((.metadata.annotations["helm.sh/hook"] // "") | test("^test") | not) | .. | select(tag == "!!map" and has("image")) | .image | select(tag == "!!str")' \
        "$RENDER" 2>/dev/null
}

echo
echo "Objects:"
yq -N '.kind' "$RENDER" | grep -v '^null$' | sort | uniq -c | sort -rn | sed 's/^/  /'
echo
echo "Images:"
{ images | grep -v -E '^(null)?$' || echo "(none)"; } | sort -u | sed 's/^/  /'

problems=0
if images | grep -E ':latest(@|$)|^[^:@]+$' | grep -v -E '^(null)?$'; then
    echo "✘ images without a pinned tag (above)" >&2
    problems=$((problems + 1))
fi
literal=$(yq -N 'select(.kind == "Secret" and (.data != null or .stringData != null)) | .metadata.name' "$RENDER" | grep -v '^null$' || true)
[ -z "$literal" ] || echo "! Secrets with literal data — check none holds a credential: $(echo "$literal" | tr '\n' ' ')" >&2
if grep -n '{{`' "$RENDER" >&2; then
    echo "✘ escaped template left in the output (above)" >&2
    problems=$((problems + 1))
fi
# argocd-cm: every multi-line value is YAML read by the controller; a broken resource.exclusions or
# ignoreDifferences crash-loops it, and then Argo CD cannot sync the fix by itself. Health checks
# (resource.customizations.health.*) are Lua, not YAML: skipped.
if yq -e 'select(.kind == "ConfigMap" and .metadata.name == "argocd-cm")' "$RENDER" >/dev/null 2>&1; then
    for key in $(yq -N 'select(.kind == "ConfigMap" and .metadata.name == "argocd-cm") | .data | to_entries | .[] | select(.value | test("\n")) | select(.key | test("^resource\.customizations\.health\.") | not) | .key' "$RENDER"); do
        if ! K="$key" yq -N 'select(.kind == "ConfigMap" and .metadata.name == "argocd-cm") | .data[strenv(K)]' "$RENDER" | yq -e '.' >/dev/null 2>&1; then
            echo "✘ argocd-cm $key is not valid YAML" >&2
            problems=$((problems + 1))
        fi
    done
fi
# ApplicationSet templates must reach Argo CD as plain {{ ... }} expressions
if yq -e 'select(.kind == "ApplicationSet")' "$RENDER" >/dev/null 2>&1; then
    for name in $(yq -N 'select(.kind == "ApplicationSet") | .spec.template.metadata.name' "$RENDER" | tr -d ' '); do
        # one plain expression, optionally with a literal prefix (vps-{{.path.basename}})
        echo "$name" | grep -qE '^[a-z0-9-]*\{\{\.[A-Za-z.]+\}\}$' ||
            { echo "✘ ApplicationSet template name '$name' is not a plain Argo CD expression" >&2; problems=$((problems + 1)); }
    done
fi

[ -n "$OUT" ] && cp "$RENDER" "$OUT" && echo && echo "Manifests saved to $OUT"
[ "$problems" -eq 0 ] || exit 1
echo
echo "✔ helm-charts/$APP renders ($ENV)"
