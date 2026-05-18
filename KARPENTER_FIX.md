# Karpenter CrashLoopBackOff Fix

## Problem
Karpenter v0.36.2 pods were crashing with error:
```
panic: failed to setup nodeclaim provider id indexer: no matches for kind "NodeClaim" in version "karpenter.sh/v1beta1"
```

## Root Cause
The Helm chart installs CRDs asynchronously, but the Karpenter controller pods start immediately and fail if CRDs aren't fully established. This is a known race condition with Karpenter Helm installations.

## Solution
**Install CRDs explicitly BEFORE the Helm chart**, then use `--skip-crds` flag during Helm install.

### Changes Made to `.gitlab-ci.yml`

1. **Delete old CRDs before installation** (lines ~1096)
   ```bash
   kubectl delete crd nodepools.karpenter.sh nodeclaims.karpenter.sh \
     ec2nodeclasses.karpenter.k8s.aws nodeoverlays.karpenter.sh 2>/dev/null || true
   ```

2. **Install CRDs explicitly from upstream** (lines ~1110-1117)
   ```bash
   kubectl apply -f "https://raw.githubusercontent.com/aws/karpenter-provider-aws/v${KARPENTER_VERSION}/pkg/apis/crds/karpenter.sh_nodepools.yaml"
   kubectl apply -f "https://raw.githubusercontent.com/aws/karpenter-provider-aws/v${KARPENTER_VERSION}/pkg/apis/crds/karpenter.sh_nodeclaims.yaml"
   kubectl apply -f "https://raw.githubusercontent.com/aws/karpenter-provider-aws/v${KARPENTER_VERSION}/pkg/apis/crds/karpenter.k8s.aws_ec2nodeclasses.yaml"
   ```

3. **Wait for CRDs to be established** (lines ~1120-1123)
   ```bash
   kubectl wait --for condition=established --timeout=60s crd/nodepools.karpenter.sh
   kubectl wait --for condition=established --timeout=60s crd/nodeclaims.karpenter.sh
   kubectl wait --for condition=established --timeout=60s crd/ec2nodeclasses.karpenter.k8s.aws
   ```

4. **Add `--skip-crds` and `--wait` to Helm install** (line ~1143)
   ```bash
   helm upgrade --install karpenter oci://public.ecr.aws/karpenter/karpenter \
     --skip-crds \
     --wait \
     --timeout=10m
   ```

5. **Improved pod readiness check** (lines ~1155-1165)
   - Use `kubectl wait --for=condition=ready` instead of manual polling
   - Show logs and describe pods if wait fails
   - Exit immediately on failure

## Expected Result
- CRDs installed and established BEFORE controller pods start
- Karpenter pods reach `Running` state without restarts
- No more `CrashLoopBackOff` errors
- Pipeline proceeds to `qdrant_deployment` stage successfully

## Manual Verification (if needed)
```bash
# Check CRDs exist
kubectl get crd | grep karpenter

# Check pods are running
kubectl get pods -n kube-system -l app.kubernetes.io/name=karpenter

# Check logs for errors
kubectl logs -n kube-system -l app.kubernetes.io/name=karpenter --tail=50

# Verify controller is ready
kubectl get deployment karpenter -n kube-system
```

## Reference
- Karpenter Installation Docs: https://karpenter.sh/docs/getting-started/getting-started-with-karpenter/
- Known Issue: https://github.com/aws/karpenter/issues/4321 (CRD timing race condition)
