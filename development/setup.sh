#!/bin/bash

# Simple AWS ECS deployment script for model monitoring
# No load balancer - direct access for 2 users

echo "🚀 Setting up Model Monitoring on AWS ECS"
echo "Cost: ~$20/month for 2 users"
echo ""

# Configuration
CLUSTER_NAME="model-monitoring"
SERVICE_NAME="monitoring-service"
REGION="us-east-1"

# Check if AWS CLI is configured
if ! aws sts get-caller-identity &>/dev/null; then
    echo "❌ AWS CLI not configured. Run 'aws configure' first"
    exit 1
fi

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
echo "📋 Account ID: $ACCOUNT_ID"
echo "📍 Region: $REGION"
echo ""

# Create ECS cluster
echo "1️⃣ Creating ECS cluster..."
aws ecs create-cluster --cluster-name $CLUSTER_NAME --region $REGION

# Create task definition
echo "2️⃣ Creating task definition..."
cat > task-definition.json << EOF
{
  "family": "model-monitoring",
  "networkMode": "awsvpc",
  "requiresCompatibilities": ["FARGATE"],
  "cpu": "1024",
  "memory": "2048",
  "executionRoleArn": "arn:aws:iam::$ACCOUNT_ID:role/ecsTaskExecutionRole",
  "containerDefinitions": [
    {
      "name": "postgres",
      "image": "postgres:13-alpine",
      "essential": true,
      "memory": 512,
      "environment": [
        {"name": "POSTGRES_USER", "value": "authenta"},
        {"name": "POSTGRES_PASSWORD", "value": "Authenta@321"},
        {"name": "POSTGRES_DB", "value": "authenta_model_monitoring"}
      ],
      "portMappings": [{"containerPort": 5432, "protocol": "tcp"}],
      "mountPoints": [
        {
          "sourceVolume": "postgres-data",
          "containerPath": "/var/lib/postgresql/data"
        }
      ],
      "logConfiguration": {
        "logDriver": "awslogs",
        "options": {
          "awslogs-group": "/ecs/model-monitoring",
          "awslogs-region": "$REGION",
          "awslogs-stream-prefix": "postgres"
        }
      }
    },
    {
      "name": "grafana",
      "image": "grafana/grafana:latest",
      "essential": true,
      "memory": 1024,
      "environment": [
        {"name": "GF_SECURITY_ADMIN_PASSWORD", "value": "admin123"},
        {"name": "GF_DATABASE_TYPE", "value": "postgres"},
        {"name": "GF_DATABASE_HOST", "value": "localhost:5432"},
        {"name": "GF_DATABASE_NAME", "value": "authenta_model_monitoring"},
        {"name": "GF_DATABASE_USER", "value": "authenta"},
        {"name": "GF_DATABASE_PASSWORD", "value": "Authenta@321"}
      ],
      "portMappings": [{"containerPort": 3000, "protocol": "tcp"}],
      "dependsOn": [
        {
          "containerName": "postgres",
          "condition": "START"
        }
      ],
      "mountPoints": [
        {
          "sourceVolume": "grafana-data",
          "containerPath": "/var/lib/grafana"
        }
      ],
      "logConfiguration": {
        "logDriver": "awslogs",
        "options": {
          "awslogs-group": "/ecs/model-monitoring",
          "awslogs-region": "$REGION",
          "awslogs-stream-prefix": "grafana"
        }
      }
    },
    {
      "name": "adminer",
      "image": "adminer:latest",
      "essential": false,
      "memory": 512,
      "portMappings": [{"containerPort": 8080, "protocol": "tcp"}],
      "dependsOn": [
        {
          "containerName": "postgres",
          "condition": "START"
        }
      ],
      "logConfiguration": {
        "logDriver": "awslogs",
        "options": {
          "awslogs-group": "/ecs/model-monitoring",
          "awslogs-region": "$REGION",
          "awslogs-stream-prefix": "adminer"
        }
      }
    }
  ],
  "volumes": [
    {
      "name": "postgres-data"
    },
    {
      "name": "grafana-data"
    }
  ]
}
EOF

aws ecs register-task-definition --cli-input-json file://task-definition.json --region $REGION

echo "3️⃣ Creating basic networking..."
# Get default VPC
VPC_ID=$(aws ec2 describe-vpcs --filters "Name=isDefault,Values=true" --query 'Vpcs[0].VpcId' --output text --region $REGION)
SUBNET_ID=$(aws ec2 describe-subnets --filters "Name=vpc-id,Values=$VPC_ID" --query 'Subnets[0].SubnetId' --output text --region $REGION)

# Create security group
SG_ID=$(aws ec2 create-security-group \
    --group-name model-monitoring-sg \
    --description "Model monitoring access" \
    --vpc-id $VPC_ID \
    --query 'GroupId' \
    --output text \
    --region $REGION)

# Get your IP
YOUR_IP=$(curl -s ifconfig.me)
echo "🔒 Your IP: $YOUR_IP"

# Add rules
aws ec2 authorize-security-group-ingress --group-id $SG_ID --protocol tcp --port 3000 --cidr $YOUR_IP/32 --region $REGION
aws ec2 authorize-security-group-ingress --group-id $SG_ID --protocol tcp --port 8080 --cidr $YOUR_IP/32 --region $REGION

# Create log group
aws logs create-log-group --log-group-name "/ecs/model-monitoring" --region $REGION 2>/dev/null || true

echo "4️⃣ Starting ECS service..."
aws ecs create-service \
    --cluster $CLUSTER_NAME \
    --service-name $SERVICE_NAME \
    --task-definition model-monitoring:1 \
    --desired-count 1 \
    --launch-type FARGATE \
    --network-configuration "awsvpcConfiguration={subnets=[$SUBNET_ID],securityGroups=[$SG_ID],assignPublicIp=ENABLED}" \
    --region $REGION

echo "⏳ Waiting for service to start..."
sleep 60

# Get public IP
TASK_ARN=$(aws ecs list-tasks --cluster $CLUSTER_NAME --service-name $SERVICE_NAME --query 'taskArns[0]' --output text --region $REGION)
if [ "$TASK_ARN" != "None" ]; then
    ENI_ID=$(aws ecs describe-tasks --cluster $CLUSTER_NAME --tasks $TASK_ARN --query 'tasks[0].attachments[0].details[?name==`networkInterfaceId`].value' --output text --region $REGION)
    PUBLIC_IP=$(aws ec2 describe-network-interfaces --network-interface-ids $ENI_ID --query 'NetworkInterfaces[0].Association.PublicIp' --output text --region $REGION)
    
    echo ""
    echo "🎉 Setup complete!"
    echo "💰 Monthly cost: ~$20"
    echo ""
    echo "🌐 Access your services:"
    echo "📊 Grafana:  http://$PUBLIC_IP:3000 (admin/admin123)"
    echo "🗄️  Adminer: http://$PUBLIC_IP:8080"
    echo ""
    echo "🗑️  To delete everything:"
    echo "aws ecs delete-service --cluster $CLUSTER_NAME --service $SERVICE_NAME --force --region $REGION"
    echo "aws ecs delete-cluster --cluster $CLUSTER_NAME --region $REGION"
    echo "aws ec2 delete-security-group --group-id $SG_ID --region $REGION"
else
    echo "❌ Failed to get task details. Check ECS console."
fi

# Cleanup
rm -f task-definition.json