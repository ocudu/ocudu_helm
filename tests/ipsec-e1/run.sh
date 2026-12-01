#!/usr/bin/env bash

# SPDX-FileCopyrightText: Copyright (C) 2021-2026 Software Radio Systems Limited
# SPDX-License-Identifier: BSD-3-Clause-Open-MPI

# E1 over IPsec, end to end, on a throwaway kind cluster: the ocudu-cu-cp and ocudu-cu-up
# charts from this checkout, the sidecar image built from this checkout, and cert-manager
# issuing the certificates. No radio, no UE, no core.
#
# Passes when the E1 child SA is INSTALLED on both ends and E1 Setup completed. E1 Setup is
# itself traffic through the tunnel: the application binds only to the protected address,
# so it cannot have taken another path.
#
# Needs docker, kind, kubectl and helm. KEEP=1 leaves the cluster up afterwards.

set -euo pipefail

cd "$(dirname "$0")/../.."
DIR=tests/ipsec-e1
CLUSTER=ocudu-ipsec
CU_IMAGE_TAG=${CU_IMAGE_TAG:-ubuntu-24.04-avx2-latest}
CERT_MANAGER_VERSION=${CERT_MANAGER_VERSION:-v1.18.2}
TIMEOUT=${TIMEOUT:-300s}

log() { echo "=== $*"; }

dump() {
    log "FAILED, cluster state follows"
    kubectl get pods -A -o wide || true
    for app in ocudu-cu-cp ocudu-cu-up; do
        kubectl describe pod -l app.kubernetes.io/name=$app | tail -40 || true
        for c in ipsec $app; do
            log "$app/$c logs"
            kubectl logs -l app.kubernetes.io/name=$app -c $c --tail=100 || true
        done
    done
}

cleanup() {
    rc=$?
    [ $rc -eq 0 ] || dump
    [ "${KEEP:-0}" = 1 ] || kind delete cluster --name "$CLUSTER"
    exit $rc
}

kind get clusters | grep -qx "$CLUSTER" || kind create cluster --name "$CLUSTER" --wait 120s
trap cleanup EXIT
# Never act on whatever context is current: with the cluster reused, that can be any cluster.
# The context's cluster entry keeps CI's patched API server address.
kubectl() { command kubectl --context "kind-$CLUSTER" "$@"; }
helm() { command helm --kube-context "kind-$CLUSTER" "$@"; }
# Inside a pod, as on a Kubernetes CI runner, kubectl and helm otherwise fall back to the
# pod's own namespace, which does not exist in kind.
command kubectl config set-context "kind-$CLUSTER" --namespace=default

log "images"
docker build -q -t ipsec-sidecar:ci images/ipsec-sidecar
kind load docker-image --name "$CLUSTER" ipsec-sidecar:ci
for i in cu-cp cu-up; do
    img=registry.gitlab.com/ocudu/ocudu/images/$i:$CU_IMAGE_TAG
    docker pull -q "$img"
    kind load docker-image --name "$CLUSTER" "$img"
done

log "cert-manager"
kubectl apply -f "https://github.com/cert-manager/cert-manager/releases/download/$CERT_MANAGER_VERSION/cert-manager.yaml" >/dev/null
kubectl -n cert-manager wait --for=condition=Available deploy --all --timeout="$TIMEOUT"
# The webhook reports Available before it answers, so the first apply can be refused.
for _ in $(seq 30); do kubectl apply -f $DIR/issuer.yaml >/dev/null 2>&1 && break; sleep 2; done
kubectl apply -f $DIR/issuer.yaml
kubectl wait --for=condition=Ready certificate/ipsec-ca --timeout="$TIMEOUT"

log "charts"
# A reused cluster runs pods from the previous run, and fixed image tags do not roll them.
helm uninstall --ignore-not-found --wait ocudu-cu-cp ocudu-cu-up
for c in cu-cp cu-up; do
    helm upgrade --install ocudu-$c charts/ocudu-$c -f $DIR/$c-values.yaml --set image.tag="$CU_IMAGE_TAG"
done
# The CU-UP's sidecar has a readiness probe: it passes only once the tunnel is up.
for c in cu-cp cu-up; do
    kubectl rollout status deploy/ocudu-$c --timeout="$TIMEOUT"
done

log "checks"
fail() { echo "FAIL: $*"; exit 1; }

for c in cu-cp cu-up; do
    sas=$(kubectl exec deploy/ocudu-$c -c ipsec -- swanctl --list-sas)
    echo "$sas"
    grep -qE '^[[:space:]]+e1:[[:space:]]*#.*INSTALLED' <<<"$sas" || fail "$c: e1 child SA not INSTALLED"
done

# From `e1ap_level: info`.
kubectl logs deploy/ocudu-cu-up -c ocudu-cu-up | grep '"E1AP CU-UP Setup Procedure" finalized' \
    || fail "cu-up: E1 Setup did not finish"

log "PASS"
