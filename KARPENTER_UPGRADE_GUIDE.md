# Karpenter Version Mismatch Fix

## Problem Summary

The cluster has a version mismatch:
- **Karpenter Controller**: v0.36.2 (expects `v1beta1` CRDs)
- **CRDs being installed**: v1.5.0 (uses `v1` API)
- **Error**: "the server could not find the requested resource"

## Root Cause

Karpenter v1.0+ removed the `v1beta1` API and migrated to `v1`. The old controller (0.36.2) cannot work with v1 CRDs.

## Summary of Automated CI Changes

The `.gitlab-ci.yml` `karpenter_setup` stage now automatically:
1. Detects and removes old Karpenter v0.36.2 deployments
2. Cleans up v1beta1 CRDs
3. Installs v1.5.0 CRDs using OCI Helm chart
4. Creates the ServiceAccount if missing
5. Installs Karpenter v1.5.0 controller using OCI Helm chart
6. Applies the updated NodePool and EC2NodeClass from `karpenter-provisioner.yaml`

**No manual intervention needed** - just push the changes and the pipeline handles everything.

## Changes Made

### 1. Updated `karpenter-provisioner.yaml`
- Changed `apiVersion: karpenter.sh/v1beta1` → `karpenter.sh/v1`
- Changed `apiVersion: karpenter.k8s.aws/v1beta1` → `karpenter.k8s.aws/v1`
- Updated `nodeClassRef` format:
  ```yaml
  # OLD (v1beta1)
  nodeClassRef:
    apiVersion: karpenter.k8s.aws/v1beta1
    kind: EC2NodeClass
    name: qdrant-node-class

  # NEW (v1)
  nodeClassRef:
    group: karpenter.k8s.aws
    kind: EC2NodeClass
    name: qdrant-node-class
  ```
- Updated disruption settings:
  - `consolidationPolicy: WhenUnderutilized` → `WhenEmptyOrUnderutilized`
  - `consolidateAfter: 30s` → `1m`
  - Removed `expireAfter` (use TTL in v1 instead)

### 2. Updated `.gitlab-ci.yml` karpenter_setup stage
- Added Helm installation in `before_script`
- Modified script to:
  1. Backup existing NodePool/EC2NodeClass resources
  2. Delete old Karpenter v0.36.2 deployment
  3. Clean up v1beta1 CRDs
  4. Install Karpenter v1.5.0 using Helm chart
  5. Apply NodePool and EC2NodeClass with v1 API

## Manual Fix for Current Cluster (IMPORTANT!)

Since the cluster is already broken, run these commands from the jumpbox server:

```bash
# 1. Configure kubeconfig
aws eks update-kubeconfig --region us-west-2 --name qdrant-dev-EKS

# 2. Backup existing resources (if any)
kubectl get nodepool -A -o yaml > nodepool-backup.yaml 2>/dev/null || true
kubectl get ec2nodeclass -A -o yaml > ec2nodeclass-backup.yaml 2>/dev/null || true

# 3. Delete old Karpenter deployment
kubectl delete deployment karpenter -n kube-system

# 4. Delete old CRDs (this will also delete any NodePool/EC2NodeClass resources)
kubectl delete crd nodepools.karpenter.sh
kubectl delete crd nodeclaims.karpenter.sh
kubectl delete crd ec2nodeclasses.karpenter.k8s.aws

# 5. Install Helm (if not already installed)
wget https://get.helm.sh/helm-v3.15.4-linux-amd64.tar.gz
tar -zxf helm-v3.15.4-linux-amd64.tar.gz
sudo mv linux-amd64/helm /usr/local/bin/helm

# 6. Add Karpenter Helm repo
helm repo add karpenter https://charts.karpenter.sh/
helm repo update

# 7. Install Karpenter v1.5.0
CLUSTER_NAME="qdrant-dev-EKS"

helm upgrade --install karpenter karpenter/karpenter \
  --namespace kube-system \
  --version 1.5.0 \
  --set serviceAccount.create=false \
  --set serviceAccount.name=karpenter \
  --set settings.clusterName="${CLUSTER_NAME}" \
  --set settings.interruptionQueue="${CLUSTER_NAME}" \
  --set controller.resources.requests.cpu=1 \
  --set controller.resources.requests.memory=1Gi \
  --set controller.resources.limits.cpu=1 \
  --set controller.resources.limits.memory=1Gi \
  --set tolerations[0].key=workload \
  --set tolerations[0].operator=Equal \
  --set tolerations[0].value=qdrant \
  --set tolerations[0].effect=NoSchedule \
  --wait --timeout=300s

# 8. Wait for Karpenter to be ready
kubectl rollout status deployment karpenter -n kube-system --timeout=120s

# 9. Verify CRDs are established
kubectl wait --for=condition=Established crd/nodepools.karpenter.sh --timeout=60s
kubectl wait --for=condition=Established crd/ec2nodeclasses.karpenter.k8s.aws --timeout=60s

# 10. Clone the repo and apply the updated NodePool and EC2NodeClass
git clone <your-repo-url>
cd vector-db
git checkout dev

# Replace placeholders and apply
sed -e "s/\${CLUSTER_NAME}/qdrant-dev-EKS/g" \
    -e "s/\${ENVIRONMENT}/dev/g" \
    qdrant_deployment/qdrant_setup/karpenter-provisioner.yaml | kubectl apply -f -

# 11. Verify
kubectl get nodepool qdrant-pool -o yaml
kubectl get ec2nodeclass qdrant-node-class -o yaml
kubectl logs -n kube-system -l app.kubernetes.io/name=karpenter --tail=50
```

## Verification

After the fix, check:

```bash
# 1. Karpenter controller version
kubectl get deployment karpenter -n kube-system \
  -o jsonpath='{.spec.template.spec.containers[0].image}'
# Should show: public.ecr.aws/karpenter/controller:1.5.0 or similar

# 2. No errors in logs
kubectl logs -n kube-system -l app.kubernetes.io/name=karpenter --tail=100

# 3. NodePool and EC2NodeClass exist
kubectl get nodepool
kubectl get ec2nodeclass

# 4. CRD versions
kubectl get crd nodepools.karpenter.sh -o jsonpath='{.spec.versions[*].name}'
# Should show: v1

kubectl get crd ec2nodeclasses.karpenter.k8s.aws -o jsonpath='{.spec.versions[*].name}'
# Should show: v1
```

## Next Steps

1. **Manual fix first**: Apply the manual fix above to unblock the current cluster
2. **Commit changes**: The changes to `.gitlab-ci.yml` and `karpenter-provisioner.yaml` are already made
3. **Test the pipeline**: Push to a test branch and verify the karpenter_setup stage works
4. **Deploy**: Merge to dev once validated

## API Migration Notes (v1beta1 → v1)

Key changes in Karpenter v1:
- `apiVersion: karpenter.sh/v1beta1` → `karpenter.sh/v1`
- `nodeClassRef.apiVersion` → `nodeClassRef.group`
- Disruption budgets have new syntax
- `expireAfter` is deprecated (use TTL)
- `consolidationPolicy: WhenUnderutilized` → `WhenEmptyOrUnderutilized`

For full migration guide, see: https://karpenter.sh/docs/upgrading/upgrade-guide/
