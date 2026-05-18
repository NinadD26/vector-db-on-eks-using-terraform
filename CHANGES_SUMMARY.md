# Karpenter Upgrade Summary

## Problem Fixed
The cluster had a version mismatch between Karpenter controller (v0.36.2) and CRDs (v1.5.0), causing the error:
```
the server could not find the requested resource (post nodepools.karpenter.sh)
```

## Solution
Upgraded Karpenter from v0.36.2 to v1.5.0 and migrated from v1beta1 to v1 API.

## Files Changed

### 1. `.gitlab-ci.yml`
**Changes in `karpenter_setup` stage:**
- Added Helm installation in `before_script`
- Modified script to handle full upgrade automatically:
  - Detects and removes old v0.36.2 deployment
  - Cleans up v1beta1 CRDs
  - Installs CRDs using `helm template` with OCI registry
  - Creates ServiceAccount if missing
  - Installs Karpenter v1.5.0 controller using OCI Helm chart
  - Applies NodePool and EC2NodeClass with v1 API

**Key improvements:**
- Uses OCI registry: `oci://public.ecr.aws/karpenter/karpenter`
- Added `--force-conflicts` flag for CRD installation
- Added ServiceAccount creation step
- Better error handling and validation
- Added pod status check at the end

### 2. `qdrant_deployment/qdrant_setup/karpenter-provisioner.yaml`
**API version changes:**
```yaml
# Before (v1beta1)
apiVersion: karpenter.sh/v1beta1
apiVersion: karpenter.k8s.aws/v1beta1

# After (v1)
apiVersion: karpenter.sh/v1
apiVersion: karpenter.k8s.aws/v1
```

**NodeClassRef format change:**
```yaml
# Before
nodeClassRef:
  apiVersion: karpenter.k8s.aws/v1beta1
  kind: EC2NodeClass
  name: qdrant-node-class

# After
nodeClassRef:
  group: karpenter.k8s.aws
  kind: EC2NodeClass
  name: qdrant-node-class
```

**Disruption policy updates:**
```yaml
# Before
disruption:
  consolidationPolicy: WhenUnderutilized
  consolidateAfter: 30s
  expireAfter: 720h

# After
disruption:
  consolidationPolicy: WhenEmptyOrUnderutilized
  consolidateAfter: 1m
```

### 3. New Files Created
- `KARPENTER_UPGRADE_GUIDE.md` - Detailed upgrade guide with manual fix instructions
- `CHANGES_SUMMARY.md` - This file

## Manual Fix Applied (Already Done on Current Cluster)
The following manual steps were executed on the jumpbox server to fix the broken cluster:

1. ✅ Deleted old Karpenter v0.36.2 deployment
2. ✅ Deleted v1beta1 CRDs
3. ✅ Installed Helm
4. ✅ Installed Karpenter v1.5.0 CRDs
5. ✅ Created ServiceAccount `karpenter`
6. ✅ Installed Karpenter v1.5.0 controller via Helm
7. ✅ Applied NodePool and EC2NodeClass (manual YAML)

**Current cluster status:** ✅ Karpenter v1.5.0 is running successfully

## Next Steps

### 1. Commit and Push Changes
```bash
git add .gitlab-ci.yml qdrant_deployment/qdrant_setup/karpenter-provisioner.yaml KARPENTER_UPGRADE_GUIDE.md
git commit -m "Upgrade Karpenter from v0.36.2 to v1.5.0 with v1 API migration

- Migrate NodePool and EC2NodeClass from v1beta1 to v1 API
- Update CI pipeline to handle Karpenter upgrade automatically
- Use OCI Helm chart for installation
- Add ServiceAccount creation step
- Update nodeClassRef format and disruption policies

Fixes: Karpenter CRD version mismatch error"

git push origin dev
```

### 2. Test the Pipeline
The `karpenter_setup` stage will now:
- Handle the upgrade automatically
- Skip the manual steps (they're already done)
- Apply the updated NodePool/EC2NodeClass from Git
- Verify everything is working

### 3. Monitor Karpenter
After the pipeline runs, verify:
```bash
kubectl get pods -n kube-system -l app.kubernetes.io/name=karpenter
kubectl logs -n kube-system -l app.kubernetes.io/name=karpenter --tail=50 | grep -v SQS
kubectl get nodepool
kubectl get ec2nodeclass
```

## Verification Commands

### Check Karpenter Version
```bash
kubectl get deployment karpenter -n kube-system -o jsonpath='{.spec.template.spec.containers[0].image}'
# Should show: public.ecr.aws/karpenter/controller:1.5.0
```

### Check CRD Versions
```bash
kubectl get crd nodepools.karpenter.sh -o jsonpath='{.spec.versions[*].name}'
# Should show: v1

kubectl get crd ec2nodeclasses.karpenter.k8s.aws -o jsonpath='{.spec.versions[*].name}'
# Should show: v1
```

### Check Resources
```bash
kubectl get nodepool qdrant-pool -o yaml
kubectl get ec2nodeclass qdrant-node-class -o yaml
```

### Check Logs (ignore SQS errors - they're harmless)
```bash
kubectl logs -n kube-system -l app.kubernetes.io/name=karpenter --tail=100 | grep -v "SQS"
```

## Known Non-Critical Warnings

### SQS Queue Errors
```
The specified queue does not exist
```
**Impact:** None - this is for spot interruption handling, which is optional.
**Fix (if needed):** Create an SQS queue named `qdrant-dev-EKS` in AWS.

## Rollback Plan

If issues occur after deployment:

1. **Revert Git changes:**
   ```bash
   git revert HEAD
   git push origin dev
   ```

2. **Manual rollback on cluster:**
   ```bash
   # Delete v1 resources
   kubectl delete nodepool qdrant-pool
   kubectl delete ec2nodeclass qdrant-node-class
   
   # Downgrade Karpenter (not recommended - upgrade forward instead)
   ```

**Note:** It's better to fix forward rather than rollback. The v1 API is the stable version.

## References
- [Karpenter v1 Upgrade Guide](https://karpenter.sh/docs/upgrading/upgrade-guide/)
- [Karpenter v1 API Migration](https://karpenter.sh/docs/upgrading/v1-migration/)
- [Karpenter Helm Chart](https://github.com/aws/karpenter/tree/main/charts/karpenter)
