#!/bin/bash

# AWS ECS Production Deployment Script
# Run this script to deploy Authenta Model Monitoring to ECS

set -e

# Configuration
AWS_REGION="us-east-1"  # Update with your region
ECR_REPOSITORY="authenta-model-monitoring"  # Update with your ECR repo
ECS_CLUSTER="authenta-cluster"  # Update with your cluster name
ECS_SERVICE="authenta-model-monitoring-service"  # Update with your service name
TASK_FAMILY="authenta-model-monitoring"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Helper functions
log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Check prerequisites
check_prerequisites() {
    log_info "Checking prerequisites..."
    
    # Check AWS CLI
    if ! command -v aws &> /dev/null; then
        log_error "AWS CLI not found. Please install AWS CLI."
        exit 1
    fi
    
    # Check Docker
    if ! command -v docker &> /dev/null; then
        log_error "Docker not found. Please install Docker."
        exit 1
    fi
    
    # Check if AWS credentials are configured
    if ! aws sts get-caller-identity &> /dev/null; then
        log_error "AWS credentials not configured. Please run 'aws configure'."
        exit 1
    fi
    
    log_info "Prerequisites check completed."
}

# Build and push Docker image
build_and_push() {
    log_info "Building Docker image..."
    
    # Get AWS account ID
    ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
    ECR_URI="${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/${ECR_REPOSITORY}"
    
    # Login to ECR
    log_info "Logging in to ECR..."
    aws ecr get-login-password --region ${AWS_REGION} | docker login --username AWS --password-stdin ${ECR_URI}
    
    # Build image
    log_info "Building Docker image..."
    docker build -t ${ECR_REPOSITORY}:latest .
    
    # Tag image
    docker tag ${ECR_REPOSITORY}:latest ${ECR_URI}:latest
    docker tag ${ECR_REPOSITORY}:latest ${ECR_URI}:$(date +%Y%m%d-%H%M%S)
    
    # Push image
    log_info "Pushing image to ECR..."
    docker push ${ECR_URI}:latest
    docker push ${ECR_URI}:$(date +%Y%m%d-%H%M%S)
    
    log_info "Image pushed successfully: ${ECR_URI}:latest"
}

# Update task definition
update_task_definition() {
    log_info "Updating ECS task definition..."
    
    # Check if task definition file exists
    if [ ! -f "ecs-task-definition.json" ]; then
        log_error "ecs-task-definition.json not found. Please ensure it exists."
        exit 1
    fi
    
    # Register new task definition
    aws ecs register-task-definition \
        --family ${TASK_FAMILY} \
        --cli-input-json file://ecs-task-definition.json \
        --region ${AWS_REGION}
    
    log_info "Task definition updated successfully."
}

# Update ECS service
update_service() {
    log_info "Updating ECS service..."
    
    aws ecs update-service \
        --cluster ${ECS_CLUSTER} \
        --service ${ECS_SERVICE} \
        --task-definition ${TASK_FAMILY} \
        --region ${AWS_REGION}
    
    log_info "ECS service update initiated."
}

# Wait for deployment to complete
wait_for_deployment() {
    log_info "Waiting for deployment to complete..."
    
    aws ecs wait services-stable \
        --cluster ${ECS_CLUSTER} \
        --services ${ECS_SERVICE} \
        --region ${AWS_REGION}
    
    log_info "Deployment completed successfully!"
}

# Main execution
main() {
    log_info "Starting ECS deployment process..."
    
    check_prerequisites
    build_and_push
    update_task_definition
    update_service
    wait_for_deployment
    
    log_info "🎉 Deployment completed successfully!"
    log_info "Your Authenta Model Monitoring stack is now running on ECS."
}

# Run main function
main "$@"