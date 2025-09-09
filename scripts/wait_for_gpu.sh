#!/bin/bash

# Script to wait for GPU instance to be ready
# Usage: ./wait_for_gpu.sh [API_GATEWAY_URL] [TIMEOUT_MINUTES]

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
API_GATEWAY_URL=${1:-""}
TIMEOUT_MINUTES=${2:-10}
TIMEOUT_SECONDS=$((TIMEOUT_MINUTES * 60))
CHECK_INTERVAL=15

# Function to print status
print_status() {
    echo -e "${BLUE}[$(date '+%H:%M:%S')] $1${NC}"
}

print_success() {
    echo -e "${GREEN}✅ $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}⚠️  $1${NC}"
}

print_error() {
    echo -e "${RED}❌ $1${NC}"
}

# Get API Gateway URL from Terraform if not provided
if [ -z "$API_GATEWAY_URL" ]; then
    print_status "Getting API Gateway URL from Terraform..."
    
    if [ -d "infra" ]; then
        cd infra
        API_GATEWAY_URL=$(terraform output -raw api_gateway_url 2>/dev/null || echo "")
        cd ..
    fi
    
    if [ -z "$API_GATEWAY_URL" ]; then
        print_error "API Gateway URL not provided and could not be retrieved from Terraform"
        echo "Usage: $0 [API_GATEWAY_URL] [TIMEOUT_MINUTES]"
        exit 1
    fi
fi

echo -e "${BLUE}🔄 Waiting for GPU instance to be ready${NC}"
echo "=================================="
echo "API Gateway URL: $API_GATEWAY_URL"
echo "Timeout: $TIMEOUT_MINUTES minutes"
echo "Check interval: $CHECK_INTERVAL seconds"
echo ""

# Function to check GPU status
check_gpu_status() {
    local response
    response=$(curl -s "$API_GATEWAY_URL/status" --max-time 10 2>/dev/null || echo "")
    
    if [ -z "$response" ]; then
        return 1
    fi
    
    echo "$response"
    return 0
}

# Function to start GPU if stopped
start_gpu_if_stopped() {
    local status_response=$1
    
    if echo "$status_response" | grep -q '"status":"stopped"'; then
        print_status "GPU is stopped, starting it..."
        
        local start_response
        start_response=$(curl -s -X POST "$API_GATEWAY_URL/start" --max-time 30 2>/dev/null || echo "")
        
        if [ -n "$start_response" ] && echo "$start_response" | grep -q '"status":"starting"\|"status":"running"'; then
            print_success "GPU start command sent successfully"
            return 0
        else
            print_error "Failed to start GPU instance"
            return 1
        fi
    fi
    
    return 0
}

# Main waiting loop
ELAPSED=0
LAST_STATUS=""

print_status "Starting GPU readiness check..."

while [ $ELAPSED -lt $TIMEOUT_SECONDS ]; do
    # Check GPU status
    STATUS_RESPONSE=$(check_gpu_status)
    
    if [ $? -eq 0 ] && [ -n "$STATUS_RESPONSE" ]; then
        # Extract status and private IP
        STATUS=$(echo "$STATUS_RESPONSE" | grep -o '"status":"[^"]*"' | cut -d'"' -f4)
        PRIVATE_IP=$(echo "$STATUS_RESPONSE" | grep -o '"private_ip":"[^"]*"' | cut -d'"' -f4)
        
        # Only print status if it changed
        if [ "$STATUS" != "$LAST_STATUS" ]; then
            print_status "GPU Status: $STATUS"
            LAST_STATUS="$STATUS"
        fi
        
        case "$STATUS" in
            "stopped")
                start_gpu_if_stopped "$STATUS_RESPONSE"
                ;;
            "pending"|"starting")
                print_status "GPU is starting... (${ELAPSED}s elapsed)"
                ;;
            "running")
                if [ -n "$PRIVATE_IP" ]; then
                    print_success "GPU instance is running!"
                    echo "Private IP: $PRIVATE_IP"
                    echo "Total wait time: ${ELAPSED}s"
                    
                    # Optional: Test GPU backend health
                    print_status "Testing GPU backend health..."
                    GPU_HEALTH=$(curl -s "http://$PRIVATE_IP:8000/health" --max-time 10 2>/dev/null || echo "")
                    
                    if [ -n "$GPU_HEALTH" ] && echo "$GPU_HEALTH" | grep -q '"status":"healthy"'; then
                        print_success "GPU backend is healthy and ready!"
                        echo "GPU Health: $GPU_HEALTH"
                    else
                        print_warning "GPU instance is running but backend health check failed"
                        print_warning "This might be due to security group restrictions or startup time"
                    fi
                    
                    exit 0
                else
                    print_warning "GPU is running but no private IP available yet"
                fi
                ;;
            "stopping")
                print_warning "GPU is stopping, will wait for it to stop and restart"
                ;;
            *)
                print_warning "Unknown GPU status: $STATUS"
                ;;
        esac
    else
        print_warning "Failed to get GPU status, retrying..."
    fi
    
    # Wait before next check
    sleep $CHECK_INTERVAL
    ELAPSED=$((ELAPSED + CHECK_INTERVAL))
    
    # Show progress
    REMAINING=$((TIMEOUT_SECONDS - ELAPSED))
    if [ $((ELAPSED % 60)) -eq 0 ]; then
        print_status "Still waiting... (${ELAPSED}s elapsed, ${REMAINING}s remaining)"
    fi
done

# Timeout reached
print_error "Timeout reached! GPU instance did not become ready within $TIMEOUT_MINUTES minutes"
print_status "Last known status: $LAST_STATUS"

# Show final status
FINAL_STATUS=$(check_gpu_status)
if [ -n "$FINAL_STATUS" ]; then
    echo "Final status response: $FINAL_STATUS"
fi

echo ""
echo "💡 Troubleshooting tips:"
echo "  1. Check CloudWatch logs for the GPU instance"
echo "  2. Verify the instance has sufficient resources"
echo "  3. Check if the Docker image is available in ECR"
echo "  4. Ensure security groups allow necessary traffic"
echo "  5. Try manually starting the instance via AWS Console"

exit 1