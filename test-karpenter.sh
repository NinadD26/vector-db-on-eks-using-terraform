#!/bin/bash
# Test script to verify Karpenter provisioning

echo "Creating test deployment to trigger Karpenter provisioning..."

kubectl create deployment karpenter-test \
  --image=nginx:alpine \
  --replicas=1 \
  --dry-run=client -o yaml | \
kubectl patch --dry-run=client -o yaml -f - --type=merge -p '
spec:
  template:
    spec:
      nodeSelector:
        workload: qdrant
      tolerations:
      - key: workload
        operator: Equal
        value: qdrant
        effect: NoSchedule
      containers:
      - name: nginx
        resources:
          requests:
            cpu: 500m
            memory: 512Mi
' | kubectl apply -f -

echo ""
echo "Deployment created. Monitoring for node provisioning..."
echo ""
echo "Watch for NodeClaims (Karpenter's pending nodes):"
kubectl get nodeclaim -w &
WATCH_PID=$!

sleep 5
echo ""
echo "Pod status:"
kubectl get pod -l app=karpenter-test

sleep 10
kill $WATCH_PID 2>/dev/null

echo ""
echo "=== Test Results ==="
echo ""
echo "NodeClaims created by Karpenter:"
kubectl get nodeclaim
echo ""
echo "Nodes with qdrant workload label:"
kubectl get nodes -l workload=qdrant
echo ""
echo "Test pod status:"
kubectl get pod -l app=karpenter-test -o wide
echo ""
echo "EC2NodeClass status:"
kubectl get ec2nodeclass qdrant-node-class -o jsonpath='{.status}'
