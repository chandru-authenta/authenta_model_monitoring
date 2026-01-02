#!/bin/bash

# Build and deploy single container image to ECS
# Alternative to multi-container setup

echo "🚀 Building Single Container Image for ECS"

REGION="us-east-1"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REPO_NAME="model-monitoring"
IMAGE_TAG="latest"

echo "📋 Account: $ACCOUNT_ID"
echo "📦 Building single container with all services..."

# Build the Docker image
docker build -t $REPO_NAME .

# Create ECR repository if it doesn't exist
aws ecr create-repository --repository-name $REPO_NAME --region $REGION 2>/dev/null || echo "Repository already exists"

# Get ECR login
aws ecr get-login-password --region $REGION | docker login --username AWS --password-stdin $ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com

# Tag and push image
docker tag $REPO_NAME:$IMAGE_TAG $ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com/$REPO_NAME:$IMAGE_TAG
docker push $ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com/$REPO_NAME:$IMAGE_TAG

echo "✅ Image pushed to ECR"

# Create single container task definition
cat > single-task-definition.json << EOF
{
  "family": "model-monitoring-single",
  "networkMode": "awsvpc",
  "requiresCompatibilities": ["FARGATE"],
  "cpu": "1024",
  "memory": "2048",
  "executionRoleArn": "arn:aws:iam::$ACCOUNT_ID:role/ecsTaskExecutionRole",
  "containerDefinitions": [
    {
      "name": "model-monitoring-all",
      "image": "$ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com/$REPO_NAME:$IMAGE_TAG",
      "essential": true,
      "portMappings": [
        {"containerPort": 3000, "protocol": "tcp"},
        {"containerPort": 8080, "protocol": "tcp"},
        {"containerPort": 5432, "protocol": "tcp"}
      ],
      "logConfiguration": {
        "logDriver": "awslogs",
        "options": {
          "awslogs-group": "/ecs/model-monitoring-single",
          "awslogs-region": "$REGION",
          "awslogs-stream-prefix": "all-services"
        }
      }
    }
  ]
}
EOF

# Register task definition
aws ecs register-task-definition --cli-input-json file://single-task-definition.json --region $REGION

echo "📋 Single container task definition created"
echo ""
echo "🚀 To deploy:"
echo "1. Create ECS cluster: aws ecs create-cluster --cluster-name single-monitoring"
echo "2. Deploy service with this task definition: model-monitoring-single"
echo ""
echo "💡 This gives you all 3 services in ONE container"
echo "📊 Grafana: port 3000"
echo "🗄️  Adminer: port 8080" 
echo "🗃️  PostgreSQL: port 5432"

# Cleanup
rm -f single-task-definition.json