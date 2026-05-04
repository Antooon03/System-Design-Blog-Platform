#!/bin/bash

# Build and Deploy Script für Blog-Plattform
# Verwendung: ./build.sh [build|deploy|all]

set -e

NAMESPACE="blog-platform"
IMAGE_NAME="blog-platform"
IMAGE_TAG="1.0.0"

# Farben für Output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

function print_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

function print_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

function print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

function build_image() {
    print_info "Building Docker Image..."
    docker build -t ${IMAGE_NAME}:${IMAGE_TAG} .
    print_info "✓ Image built successfully: ${IMAGE_NAME}:${IMAGE_TAG}"
}

function export_image() {
    print_info "Exporting image to tar..."
    docker save ${IMAGE_NAME}:${IMAGE_TAG} > ${IMAGE_NAME}.tar
    print_info "✓ Image exported: ${IMAGE_NAME}.tar"
}

function copy_to_nodes() {
    print_info "Copying image to Raspberry Pi nodes..."
    
    # Liste der Nodes (anpassen!)
    NODES=("rpi-1" "rpi-2" "rpi-3" "rpi-4")
    
    for node in "${NODES[@]}"; do
        print_info "  → Copying to $node..."
        scp ${IMAGE_NAME}.tar pi@${node}:/tmp/ || print_warn "Failed to copy to $node"
        
        print_info "  → Importing on $node..."
        ssh pi@${node} "sudo k3s ctr images import /tmp/${IMAGE_NAME}.tar" || print_warn "Failed to import on $node"
        
        ssh pi@${node} "rm /tmp/${IMAGE_NAME}.tar" || true
    done
    
    rm ${IMAGE_NAME}.tar
    print_info "✓ Image distributed to all nodes"
}

function deploy_k8s() {
    print_info "Deploying to Kubernetes..."
    
    # Namespace
    kubectl apply -f k8s/01-namespace.yaml
    
    # MinIO (S3 Storage)
    print_info "Deploying MinIO..."
    kubectl apply -f k8s/07-minio.yaml
    
    # Wait for MinIO
    print_info "Waiting for MinIO to be ready..."
    kubectl wait --for=condition=ready pod -l app=minio -n ${NAMESPACE} --timeout=120s || print_warn "MinIO not ready yet"
    
    # Blog Platform
    print_info "Deploying Blog Platform..."
    kubectl apply -f k8s/02-secret.yaml
    kubectl apply -f k8s/03-configmap.yaml
    kubectl apply -f k8s/04-deployment.yaml
    kubectl apply -f k8s/05-service.yaml
    kubectl apply -f k8s/06-ingress.yaml
    
    # Wait for deployment
    print_info "Waiting for Blog Platform to be ready..."
    kubectl wait --for=condition=ready pod -l app=blog-platform -n ${NAMESPACE} --timeout=120s || print_warn "Blog Platform not ready yet"
    
    print_info "✓ Deployment complete!"
}

function show_status() {
    print_info "Cluster Status:"
    kubectl get all -n ${NAMESPACE}
    
    echo ""
    print_info "Logs (last 20 lines):"
    kubectl logs -n ${NAMESPACE} -l app=blog-platform --tail=20 || true
}

function create_bucket() {
    print_info "Creating MinIO bucket..."
    print_warn "Make sure 'mc' (MinIO Client) is installed!"
    
    # Port forward
    kubectl port-forward -n ${NAMESPACE} svc/minio-service 9000:9000 &
    PF_PID=$!
    sleep 3
    
    # Create bucket
    mc alias set local http://localhost:9000 minioadmin minioadmin || true
    mc mb local/blog-articles || print_warn "Bucket might already exist"
    
    kill $PF_PID 2>/dev/null || true
    print_info "✓ Bucket created"
}

function run_tests() {
    print_info "Running tests..."
    
    # Port forward
    kubectl port-forward -n ${NAMESPACE} svc/blog-platform-service 8080:80 &
    PF_PID=$!
    sleep 3
    
    # Test health
    print_info "Testing health endpoint..."
    curl -s http://localhost:8080/articles/ || print_error "Health check failed"
    
    # Create article
    print_info "Creating test article..."
    RESPONSE=$(curl -s -X POST http://localhost:8080/articles \
        -H "Content-Type: application/json" \
        -d '{
            "title": "Test Artikel",
            "author": "Automated Test",
            "body": "Dies ist ein automatisch erstellter Test-Artikel."
        }')
    
    echo "Response: $RESPONSE"
    
    # Get all articles
    print_info "Fetching all articles..."
    curl -s http://localhost:8080/articles | jq . || curl -s http://localhost:8080/articles
    
    kill $PF_PID 2>/dev/null || true
    print_info "✓ Tests complete"
}

# Main
case "${1}" in
    build)
        build_image
        ;;
    export)
        export_image
        copy_to_nodes
        ;;
    deploy)
        deploy_k8s
        show_status
        ;;
    bucket)
        create_bucket
        ;;
    test)
        run_tests
        ;;
    status)
        show_status
        ;;
    all)
        build_image
        export_image
        copy_to_nodes
        deploy_k8s
        create_bucket
        show_status
        run_tests
        ;;
    *)
        echo "Usage: $0 {build|export|deploy|bucket|test|status|all}"
        echo ""
        echo "  build   - Build Docker image"
        echo "  export  - Export and copy image to all nodes"
        echo "  deploy  - Deploy to Kubernetes"
        echo "  bucket  - Create MinIO bucket"
        echo "  test    - Run API tests"
        echo "  status  - Show cluster status"
        echo "  all     - Run everything"
        exit 1
        ;;
esac

print_info "Done!"
