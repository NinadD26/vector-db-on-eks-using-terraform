# Karpenter KMS Permission Fix

## Problem
Karpenter nodes fail to launch with error:
```
Client.InvalidKMSKey.InvalidState: The KMS key provided is in an incorrect state
```

## Root Cause
- AWS account has EBS encryption enabled by default
- Default KMS key: `ae1a3025-520a-47dc-8155-ac636c342dbd`
- `KarpenterNodeRole-qdrant` lacks permissions to use this KMS key
- Existing nodes work because they use `qdrant-dev-eks-node-role` which has KMS access

## Solution

### Step 1: Apply Terraform Changes

**File Modified:** `qdrant_deployment/iam_roles/main.tf`
- Added inline KMS policy to `KarpenterNodeRole-qdrant`

**File Modified:** `qdrant_deployment/qdrant_setup/karpenter-provisioner.yaml`  
- Changed `encrypted: false` → `encrypted: true`
- Added `kmsKeyID: "arn:aws:kms:us-west-2:235546316205:key/ae1a3025-520a-47dc-8155-ac636c342dbd"`

**Run Terraform:**
```bash
cd qdrant_deployment/iam_roles
terraform init
terraform plan
terraform apply
```

This will attach the KMS policy to the Karpenter node role.

### Step 2: Update KMS Key Policy

The IAM policy grants KarpenterNodeRole permission to **request** KMS operations, but the KMS key itself must also allow the role.

**Option A: AWS Console**
1. Go to AWS Console → KMS → Customer managed keys
2. Find key ID: `ae1a3025-520a-47dc-8155-ac636c342dbd`
3. Click "Edit" on the Key Policy
4. Add this statement to the `Statement` array:

```json
{
  "Sid": "Allow Karpenter nodes to use KMS key",
  "Effect": "Allow",
  "Principal": {
    "AWS": "arn:aws:iam::235546316205:role/KarpenterNodeRole-qdrant"
  },
  "Action": [
    "kms:Decrypt",
    "kms:DescribeKey",
    "kms:CreateGrant",
    "kms:GenerateDataKey",
    "kms:GenerateDataKeyWithoutPlaintext",
    "kms:ReEncrypt*"
  ],
  "Resource": "*"
}
```

**Option B: AWS CLI**
```bash
# Get current policy
aws kms get-key-policy \
  --key-id ae1a3025-520a-47dc-8155-ac636c342dbd \
  --policy-name default \
  --output text > kms-policy.json

# Edit kms-policy.json to add the statement above

# Apply updated policy
aws kms put-key-policy \
  --key-id ae1a3025-520a-47dc-8155-ac636c342dbd \
  --policy-name default \
  --policy file://kms-policy.json
```

### Step 3: Apply Updated Karpenter Configuration

Once Terraform and KMS policy are updated:

```bash
# From bastion or where you have kubectl access
kubectl replace --force -f qdrant_deployment/qdrant_setup/karpenter-provisioner.yaml

# Delete any stuck nodeclaims
kubectl delete nodeclaim --all

# Watch for new nodes
kubectl get nodeclaims -w
```

## Verification

After applying all changes:

1. **Check IAM Role has policy:**
   ```bash
   aws iam list-attached-role-policies --role-name KarpenterNodeRole-qdrant
   aws iam list-role-policies --role-name KarpenterNodeRole-qdrant
   ```

2. **Check KMS key policy:**
   ```bash
   aws kms get-key-policy --key-id ae1a3025-520a-47dc-8155-ac636c342dbd --policy-name default | jq '.Statement[] | select(.Principal.AWS | contains("KarpenterNodeRole"))'
   ```

3. **Test node provisioning:**
   ```bash
   kubectl apply -f - <<EOF
   apiVersion: apps/v1
   kind: Deployment
   metadata:
     name: inflate-test
   spec:
     replicas: 5
     selector:
       matchLabels:
         app: inflate
     template:
       metadata:
         labels:
           app: inflate
       spec:
         nodeSelector:
           workload: qdrant
         tolerations:
         - key: workload
           operator: Equal
           value: qdrant
           effect: NoSchedule
         containers:
         - name: inflate
           image: public.ecr.aws/docker/library/nginx:alpine
           resources:
             requests:
               cpu: "1"
               memory: 1Gi
   EOF
   
   # Watch nodeclaims
   kubectl get nodeclaims -w
   
   # Cleanup
   kubectl delete deployment inflate-test
   ```

## Files Changed

1. ✅ `qdrant_deployment/iam_roles/main.tf` - Added KMS policy to Karpenter node role
2. ✅ `qdrant_deployment/qdrant_setup/karpenter-provisioner.yaml` - Added KMS key ID to blockDeviceMappings

## Next Steps

1. Commit changes to Git
2. Run Terraform apply
3. Update KMS key policy (manual step via Console or CLI)
4. Apply updated Karpenter config
5. Test with load test

---

**Note:** The KMS key policy update (Step 2) is a **one-time manual step** because KMS key policies are typically managed outside Terraform for security reasons. Once added, it persists across deployments.
