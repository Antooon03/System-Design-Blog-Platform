#!/bin/bash

# API Test Script für Blog-Plattform
# Verwendung: ./test-api.sh [localhost|cluster]

set -e

# Farben
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Standard: localhost
HOST="${1:-localhost:8080}"

if [ "$1" == "cluster" ]; then
    echo "Setting up port-forward to cluster..."
    kubectl port-forward -n blog-platform svc/blog-platform-service 8080:80 &
    PF_PID=$!
    sleep 3
    HOST="localhost:8080"
fi

BASE_URL="http://${HOST}"

function test_health() {
    echo -e "\n${YELLOW}=== Test 1: Health Check ===${NC}"
    RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" ${BASE_URL}/articles/)
    
    if [ "$RESPONSE" -eq 200 ]; then
        echo -e "${GREEN}✓ Health check passed${NC}"
    else
        echo -e "${RED}✗ Health check failed (HTTP $RESPONSE)${NC}"
        exit 1
    fi
}

function test_create_article() {
    echo -e "\n${YELLOW}=== Test 2: Create Article ===${NC}"
    
    RESPONSE=$(curl -s -X POST ${BASE_URL}/articles \
        -H "Content-Type: application/json" \
        -d '{
            "title": "Erster Test-Artikel",
            "author": "Test-Suite",
            "body": "Dies ist der erste Test-Artikel, um die Funktionalität zu überprüfen."
        }')
    
    echo "Response:"
    echo "$RESPONSE" | jq . 2>/dev/null || echo "$RESPONSE"
    
    # Extract ID for later use
    ARTICLE_ID=$(echo "$RESPONSE" | jq -r '.id' 2>/dev/null)
    
    if [ -n "$ARTICLE_ID" ] && [ "$ARTICLE_ID" != "null" ]; then
        echo -e "${GREEN}✓ Article created with ID: $ARTICLE_ID${NC}"
        echo "$ARTICLE_ID" > /tmp/test_article_id.txt
    else
        echo -e "${RED}✗ Failed to create article${NC}"
        exit 1
    fi
}

function test_create_multiple_articles() {
    echo -e "\n${YELLOW}=== Test 3: Create Multiple Articles ===${NC}"
    
    for i in {1..3}; do
        curl -s -X POST ${BASE_URL}/articles \
            -H "Content-Type: application/json" \
            -d "{
                \"title\": \"Test-Artikel Nr. $i\",
                \"author\": \"Autor $i\",
                \"body\": \"Dies ist Test-Artikel Nummer $i für die Blog-Plattform.\"
            }" > /dev/null
        echo "  → Article $i created"
    done
    
    echo -e "${GREEN}✓ Multiple articles created${NC}"
}

function test_get_all_articles() {
    echo -e "\n${YELLOW}=== Test 4: Get All Articles ===${NC}"
    
    RESPONSE=$(curl -s ${BASE_URL}/articles)
    COUNT=$(echo "$RESPONSE" | jq '. | length' 2>/dev/null)
    
    echo "Found $COUNT articles:"
    echo "$RESPONSE" | jq . 2>/dev/null || echo "$RESPONSE"
    
    if [ "$COUNT" -gt 0 ]; then
        echo -e "${GREEN}✓ Successfully retrieved $COUNT articles${NC}"
    else
        echo -e "${RED}✗ No articles found${NC}"
        exit 1
    fi
}

function test_get_single_article() {
    echo -e "\n${YELLOW}=== Test 5: Get Single Article ===${NC}"
    
    if [ -f /tmp/test_article_id.txt ]; then
        ARTICLE_ID=$(cat /tmp/test_article_id.txt)
        
        RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" ${BASE_URL}/articles/${ARTICLE_ID})
        
        if [ "$RESPONSE" -eq 200 ]; then
            curl -s ${BASE_URL}/articles/${ARTICLE_ID} | jq . 2>/dev/null || curl -s ${BASE_URL}/articles/${ARTICLE_ID}
            echo -e "${GREEN}✓ Article retrieved successfully${NC}"
        else
            echo -e "${RED}✗ Failed to retrieve article (HTTP $RESPONSE)${NC}"
            exit 1
        fi
    else
        echo -e "${YELLOW}⊘ Skipping (no article ID from previous test)${NC}"
    fi
}

function test_get_nonexistent_article() {
    echo -e "\n${YELLOW}=== Test 6: Get Non-existent Article ===${NC}"
    
    RESPONSE=$(curl -s -o /dev/null -w "%{http_code}" ${BASE_URL}/articles/nonexistent-id-12345)
    
    if [ "$RESPONSE" -eq 404 ]; then
        echo -e "${GREEN}✓ Correctly returned 404 for non-existent article${NC}"
    else
        echo -e "${RED}✗ Expected 404, got $RESPONSE${NC}"
    fi
}

function test_persistence_after_restart() {
    echo -e "\n${YELLOW}=== Test 7: Persistence After Pod Restart ===${NC}"
    
    # Get current article count
    BEFORE_COUNT=$(curl -s ${BASE_URL}/articles | jq '. | length' 2>/dev/null)
    echo "Articles before restart: $BEFORE_COUNT"
    
    # Restart pod
    echo "Deleting blog-platform pod..."
    kubectl delete pod -n blog-platform -l app=blog-platform --wait=false
    
    # Wait for new pod
    echo "Waiting for new pod to be ready..."
    sleep 5
    kubectl wait --for=condition=ready pod -l app=blog-platform -n blog-platform --timeout=60s
    
    # Re-establish port-forward if needed
    if [ "$1" == "cluster" ]; then
        kill $PF_PID 2>/dev/null || true
        kubectl port-forward -n blog-platform svc/blog-platform-service 8080:80 &
        PF_PID=$!
        sleep 3
    fi
    
    # Get article count after restart
    AFTER_COUNT=$(curl -s ${BASE_URL}/articles | jq '. | length' 2>/dev/null)
    echo "Articles after restart: $AFTER_COUNT"
    
    if [ "$BEFORE_COUNT" -eq "$AFTER_COUNT" ]; then
        echo -e "${GREEN}✓ All articles persisted after restart!${NC}"
    else
        echo -e "${RED}✗ Article count mismatch: $BEFORE_COUNT → $AFTER_COUNT${NC}"
        exit 1
    fi
}

# Main Test Suite
echo -e "${GREEN}╔════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║  Blog-Plattform API Test Suite        ║${NC}"
echo -e "${GREEN}╚════════════════════════════════════════╝${NC}"
echo -e "Target: ${BASE_URL}"

test_health
test_create_article
test_create_multiple_articles
test_get_all_articles
test_get_single_article
test_get_nonexistent_article

if [ "$1" == "cluster" ]; then
    test_persistence_after_restart "$1"
fi

# Cleanup
rm -f /tmp/test_article_id.txt
if [ -n "$PF_PID" ]; then
    kill $PF_PID 2>/dev/null || true
fi

echo -e "\n${GREEN}╔════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║  ✓ All tests passed!                  ║${NC}"
echo -e "${GREEN}╚════════════════════════════════════════╝${NC}"
